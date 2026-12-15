import AVFoundation
import CryptoKit
import SwiftUI
import WaniKaniCore

private enum HermeticFixtureRootAdmissionSurface: String, CaseIterable {
    case authentication
    case onboardingProgress
    case theme
    case bootstrap
    case tokenValidator
    case pendingAuthenticationIntent
    case dashboard
    case reviews
    case lessons
    case lessonContentReplay
    case lessonReplayRestorePersistence
    case lessonReplaySavePersistence
    case progress
    case settings
    case settingsEntitlement
    case extraStudy
    case subjectCatalog
    case subjectSearch
    case subjectDetail
    case subjectNavigationCoordinator
    case subjectNavigationAccountScope
    case subjectNavigationCandidates
    case cachedContinuationPolicy
    case offlineReferenceBrowser
    case studyReminders
    case communityRepository
    case communityViewModel
    case communitySessionViewModel
    case communityAuthorizationBoundary
    case communityRevocationBoundary
    case reviewPresentation
    case audioPlayback
    case externalEffectsTransport

    var identifier: HermeticFixtureRootFactoryID {
        guard let identifier = HermeticFixtureRootFactoryID(rawValue: rawValue) else {
            preconditionFailure("Fixture root admission surface is missing from Core: \(rawValue)")
        }
        return identifier
    }
}

private final class HermeticFixtureRootAdmissionLedger: @unchecked Sendable {
    let runID: String

    private let lock = NSLock()
    private var constructedFactories: Set<HermeticFixtureRootFactoryID> = []
    private var exercisedFactories: Set<HermeticFixtureRootFactoryID> = []
    private var fixtureCredentialReadCount = 0
    private var realCredentialReadCount = 0
    private var unexpectedExternalRequests: [HermeticFixtureBlockedRequest] = []
    private var localMutations: [HermeticFixtureAdmissionMutation] = []

    init(runID: String) {
        self.runID = runID
    }

    func construct<Value>(
        _ surface: HermeticFixtureRootAdmissionSurface,
        build: () throws -> Value
    ) rethrows -> Value {
        let value = try build()
        withLock { constructedFactories.insert(surface.identifier) }
        return value
    }

    func exercise(
        _ surface: HermeticFixtureRootAdmissionSurface,
        operation: () async throws -> Void
    ) async rethrows {
        try await operation()
        withLock { exercisedFactories.insert(surface.identifier) }
    }

    func readFixtureCredential<Value>(_ read: () -> Value) -> Value {
        let value = read()
        withLock { fixtureCredentialReadCount += 1 }
        return value
    }

    func recordRealCredentialRead() {
        withLock { realCredentialReadCount += 1 }
    }

    func recordUnexpectedExternalRequest(_ description: String) {
        let components = description.split(separator: " ", maxSplits: 1).map(String.init)
        withLock {
            unexpectedExternalRequests.append(HermeticFixtureBlockedRequest(
                method: components.first ?? "UNKNOWN",
                path: components.count == 2 ? components[1] : description
            ))
        }
    }

    func recordLocalMutation(
        surface: HermeticFixtureRootAdmissionSurface,
        operation: String
    ) {
        withLock {
            localMutations.append(HermeticFixtureAdmissionMutation(
                factory: surface.identifier,
                operation: operation
            ))
        }
    }

    func evidence() -> HermeticFixtureRootAdmissionEvidence {
        withLock {
            HermeticFixtureRootAdmissionEvidence(
                constructedFactories: constructedFactories,
                exercisedFactories: exercisedFactories,
                fixtureCredentialReadCount: fixtureCredentialReadCount,
                realCredentialReadCount: realCredentialReadCount,
                productionDependencies: [],
                unexpectedExternalRequests: unexpectedExternalRequests,
                localMutations: localMutations
            )
        }
    }

    @discardableResult
    private func withLock<Value>(_ operation: () -> Value) -> Value {
        lock.lock()
        defer { lock.unlock() }
        return operation()
    }
}

@MainActor
private enum HermeticFixtureRootAdmissionRegistry {
    private static var ledgers: [String: HermeticFixtureRootAdmissionLedger] = [:]

    static func install(_ ledger: HermeticFixtureRootAdmissionLedger) {
        precondition(
            ledgers[ledger.runID] == nil,
            "Fixture root admission ledger already exists for run \(ledger.runID)."
        )
        ledgers[ledger.runID] = ledger
    }

    static func ledger(runID: String) -> HermeticFixtureRootAdmissionLedger? {
        ledgers[runID]
    }

    static func remove(runID: String) {
        ledgers.removeValue(forKey: runID)
    }
}

@MainActor
private func admissionConstruct<Value>(
    ledger: HermeticFixtureRootAdmissionLedger?,
    surface: HermeticFixtureRootAdmissionSurface,
    build: () throws -> Value
) rethrows -> Value {
    guard let ledger else { return try build() }
    return try ledger.construct(surface, build: build)
}

enum HermeticFixtureRootAdmissionProbeError: Error, Equatable {
    case unavailable
    case unexpectedState(surface: String, detail: String)
}

@MainActor
final class AppAuthenticationSession: ObservableObject {
    @Published private(set) var isAuthenticated: Bool
    @Published private(set) var accountRevision = 0
    @Published private(set) var transactionFailure: AuthenticationTransactionFailure?
    @Published private(set) var needsAccountRecovery = false

    private let sampleOnly: Bool
    private var fixtureToken: String?
    private let productionManager: AuthenticationManager?
    private let fixtureIsolation: FixtureIsolationBoundary?
    private let fixtureAdmissionLedger: HermeticFixtureRootAdmissionLedger?
    private let fixtureAccountSuiteName: String?
    private let fixtureAccountDefaults: UserDefaults?
    private let invalidateFixtureAccountState: (@MainActor () -> Void)?
    private let clearProductionAccountState: (@MainActor () -> Void)?
    private let checkedAccountCleanup: (@MainActor () throws -> Void)?
    private let productionAccountRevision: (@MainActor () -> Int)?
    private var fixtureLoginFailure: AuthenticationTransactionFailure?
    private var fixtureLogoutFailure: AuthenticationTransactionFailure?
    private var retainedSignInCoordinator: AuthenticationSignInCoordinator?
    private var isPerformingAccountTransition = false
    private var accountTransitionWaiters: [CheckedContinuation<Void, Never>] = []
    weak var reviewEffectCoordinator: RootReviewAccountEffectCoordinator?

    /// Native Account forms share the root's Review drain boundary. The supplied
    /// commit remains synchronous and rechecks its own attempt after the drain.
    func performAccountTransition(
        _ transition: @escaping @MainActor () -> AuthenticationTransactionResult?
    ) async -> AuthenticationTransactionResult? {
        guard !Task.isCancelled else { return nil }
        let revision = accountRevision
        // A cancelled drain still owns scope retirement until it returns. Keep
        // later verified attempts out of that scope, including after form dismissal.
        // Await in the caller's task so its cancellation still reaches the commit.
        if isPerformingAccountTransition {
            await withCheckedContinuation { accountTransitionWaiters.append($0) }
        }
        isPerformingAccountTransition = true
        defer {
            if accountTransitionWaiters.isEmpty {
                isPerformingAccountTransition = false
            } else {
                // Transfer ownership without opening a gap for another caller.
                accountTransitionWaiters.removeFirst().resume()
            }
        }
        guard !Task.isCancelled, accountRevision == revision,
              let effects = reviewEffectCoordinator else { return nil }
        func commit() -> AuthenticationTransactionResult? {
            let result = transition()
            // A partially completed cleanup retires the Settings navigation stack.
            // Hand its redacted retry to the root before SwiftUI removes the form.
            if accountRevision != revision || needsAccountRecovery {
                needsAccountRecovery = isAuthenticated && retainedSignInCoordinator?.recoveryPresentation != nil
            }
            return result
        }
        guard let generation = effects.activeGeneration else {
            // Before verified startup there are no admitted Review effects.
            return commit()
        }
        var transactionResult: AuthenticationTransactionResult?
        _ = await effects.performAfterDraining(
            expectedGeneration: generation,
            accountRevisionAfterTransition: { self.accountRevision }
        ) {
            guard !Task.isCancelled, self.accountRevision == revision else { return false }
            transactionResult = commit()
            switch transactionResult {
            case .signedOut, .authenticated(accountChanged: true): return true
            case .authenticated, .failed, nil: return false
            }
        }
        return transactionResult
    }

    func authenticationFormDidDisappear() {
        if needsAccountRecovery {
            // The only remaining copy is the in-memory, revision-bound retry.
            retainedSignInCoordinator?.cancelVerification()
        } else {
            retainedSignInCoordinator?.dismiss()
        }
    }

    func cancelAccountRecovery() {
        retainedSignInCoordinator?.dismiss()
        needsAccountRecovery = false
    }

    func signInCoordinator(validator: any APITokenValidating) -> AuthenticationSignInCoordinator {
        if let retainedSignInCoordinator { return retainedSignInCoordinator }
        let coordinator = AuthenticationSignInCoordinator(
            validator: validator, transactions: SessionAuthenticationTransactions(session: self),
            accountRevision: { [weak self] in self?.accountRevision ?? -1 }
        )
        retainedSignInCoordinator = coordinator
        return coordinator
    }

    var apiToken: String? {
        if let productionManager {
            fixtureAdmissionLedger?.recordRealCredentialRead()
            return productionManager.apiToken
        }
        guard let fixtureAdmissionLedger else { return fixtureToken }
        return fixtureAdmissionLedger.readFixtureCredential { fixtureToken }
    }

    private init(
        isAuthenticated: Bool,
        fixtureToken: String?,
        productionManager: AuthenticationManager?,
        fixtureIsolation: FixtureIsolationBoundary?,
        fixtureAdmissionLedger: HermeticFixtureRootAdmissionLedger?,
        fixtureAccountSuiteName: String?,
        fixtureAccountDefaults: UserDefaults?,
        invalidateFixtureAccountState: (@MainActor () -> Void)?,
        clearProductionAccountState: (@MainActor () -> Void)?,
        fixtureLoginFailure: AuthenticationTransactionFailure? = nil,
        fixtureLogoutFailure: AuthenticationTransactionFailure? = nil,
        checkedAccountCleanup: (@MainActor () throws -> Void)? = nil,
        productionAccountRevision: (@MainActor () -> Int)? = nil,
        sampleOnly: Bool = false
    ) {
        self.sampleOnly = sampleOnly
        self.isAuthenticated = isAuthenticated
        transactionFailure = productionManager?.transactionFailure
        self.fixtureToken = fixtureToken
        self.productionManager = productionManager
        self.fixtureIsolation = fixtureIsolation
        self.fixtureAdmissionLedger = fixtureAdmissionLedger
        self.fixtureAccountSuiteName = fixtureAccountSuiteName
        self.fixtureAccountDefaults = fixtureAccountDefaults
        self.invalidateFixtureAccountState = invalidateFixtureAccountState
        self.clearProductionAccountState = clearProductionAccountState
        self.fixtureLoginFailure = fixtureLoginFailure
        self.fixtureLogoutFailure = fixtureLogoutFailure
        self.checkedAccountCleanup = checkedAccountCleanup
        self.productionAccountRevision = productionAccountRevision
        self.accountRevision = productionAccountRevision?() ?? 0
    }

    /// Settings requires a session object. This one has no credential or storage backend.
    static func sampleAccount() -> AppAuthenticationSession {
        AppAuthenticationSession(
            isAuthenticated: false,
            fixtureToken: nil,
            productionManager: nil,
            fixtureIsolation: nil,
            fixtureAdmissionLedger: nil,
            fixtureAccountSuiteName: nil,
            fixtureAccountDefaults: nil,
            invalidateFixtureAccountState: nil,
            clearProductionAccountState: nil,
            sampleOnly: true
        )
    }

    static func production(
        _ manager: AuthenticationManager,
        checkedAccountCleanup: @escaping @MainActor () throws -> Void = {},
        clearAccountState: @escaping @MainActor () -> Void = {},
        accountRevision: (@MainActor () -> Int)? = nil
    ) -> AppAuthenticationSession {
        ProductionDependencyConstructionAudit.preconditionProductionMode(
            .appAuthenticationSession
        )
        return AppAuthenticationSession(
            isAuthenticated: manager.isAuthenticated,
            fixtureToken: nil,
            productionManager: manager,
            fixtureIsolation: nil,
            fixtureAdmissionLedger: nil,
            fixtureAccountSuiteName: nil,
            fixtureAccountDefaults: nil,
            invalidateFixtureAccountState: nil,
            clearProductionAccountState: clearAccountState,
            checkedAccountCleanup: checkedAccountCleanup,
            productionAccountRevision: accountRevision
        )
    }

    static func fixture(
        authenticated: Bool,
        isolation: FixtureIsolationBoundary,
        accountSuiteName: String,
        accountDefaults: UserDefaults,
        invalidateAccountState: @escaping @MainActor () -> Void = {},
        loginFailure: AuthenticationTransactionFailure? = nil,
        logoutFailure: AuthenticationTransactionFailure? = nil,
        checkedAccountCleanup: @escaping @MainActor () throws -> Void = {}
    ) -> AppAuthenticationSession {
        fixture(
            authenticated: authenticated,
            isolation: isolation,
            admissionLedger: nil,
            accountSuiteName: accountSuiteName,
            accountDefaults: accountDefaults,
            invalidateAccountState: invalidateAccountState,
            loginFailure: loginFailure,
            logoutFailure: logoutFailure,
            checkedAccountCleanup: checkedAccountCleanup
        )
    }

    fileprivate static func fixture(
        authenticated: Bool,
        isolation: FixtureIsolationBoundary,
        admissionLedger: HermeticFixtureRootAdmissionLedger?,
        accountSuiteName: String,
        accountDefaults: UserDefaults,
        invalidateAccountState: @escaping @MainActor () -> Void = {},
        loginFailure: AuthenticationTransactionFailure? = nil,
        logoutFailure: AuthenticationTransactionFailure? = nil,
        checkedAccountCleanup: @escaping @MainActor () throws -> Void = {}
    ) -> AppAuthenticationSession {
        AppAuthenticationSession(
            isAuthenticated: authenticated,
            fixtureToken: authenticated ? "fixture-account-token" : nil,
            productionManager: nil,
            fixtureIsolation: isolation,
            fixtureAdmissionLedger: admissionLedger,
            fixtureAccountSuiteName: accountSuiteName,
            fixtureAccountDefaults: accountDefaults,
            invalidateFixtureAccountState: invalidateAccountState,
            clearProductionAccountState: nil,
            fixtureLoginFailure: loginFailure,
            fixtureLogoutFailure: logoutFailure,
            checkedAccountCleanup: checkedAccountCleanup
        )
    }

    func loginDisposition(for apiKey: String) -> AuthenticationLoginDisposition {
        guard !sampleOnly else { return .unavailable }
        if let productionManager { return productionManager.loginDisposition(for: apiKey) }
        guard let current = fixtureToken else { return .connect }
        if current == apiKey { return .unchanged }
        #if DEBUG
        if let defaults = fixtureAccountDefaults,
           UITestDashboardFixture.hasUnfinishedStudy(in: defaults) { return .unfinishedWork }
        #endif
        if let defaults = fixtureAccountDefaults,
           CachedAccountMutationInspection.pendingCount(in: defaults) > 0
            || CachedAccountMutationInspection.hasReplyDraft(in: defaults) { return .unfinishedWork }
        return .confirmReplacement
    }

    @discardableResult
    func login(apiKey: String) -> AuthenticationTransactionResult {
        guard !sampleOnly else { return .failed(.credentialSave) }
        let initialRevision = accountRevision
        let initiallyAuthenticated = isAuthenticated
        defer {
            if initialRevision != accountRevision || initiallyAuthenticated != isAuthenticated {
                retainedSignInCoordinator?.accountDidChange()
            }
        }
        if let productionManager {
            defer { synchronizeProductionRevision() }
            let hadAuthenticatedAccount = productionManager.isAuthenticated
            let result = productionManager.login(apiKey: apiKey) {
                try checkedAccountCleanup?()
            }
            isAuthenticated = productionManager.isAuthenticated
            switch result {
            case .authenticated(accountChanged: true):
                clearProductionAccountState?()
                advanceProductionRevision()
                transactionFailure = nil
            case .authenticated, .signedOut:
                transactionFailure = nil
            case .failed(let failure):
                if failure == .credentialSave, hadAuthenticatedAccount {
                    // Replacing an existing credential clears account
                    // persistence before saving the replacement. Rotate root
                    // generations even when that save does not complete.
                    clearProductionAccountState?()
                    advanceProductionRevision()
                } else if failure == .accountClear, hadAuthenticatedAccount {
                    // Cleanup may have revoked navigation leases or partially
                    // cleared files. Rebuild owners without clearing unrelated
                    // preferences when the credential transition did not commit.
                    advanceProductionRevision()
                }
                transactionFailure = failure
            }
            return result
        }

        if let failure = fixtureLoginFailure {
            fixtureLoginFailure = nil
            // Only a failed credential read occurs before replacement cleanup.
            if isAuthenticated, fixtureToken != apiKey, failure == .accountClear || failure == .credentialSave {
                accountRevision += 1
            }
            transactionFailure = failure
            fixtureIsolation?.recordMutation(
                kind: .authenticationLogin,
                payload: ["credential": "redacted"],
                result: .failed(Self.fixtureFailureLabel(failure))
            )
            return .failed(failure)
        }

        let currentToken = fixtureToken
        let accountChanged = currentToken != apiKey
        if accountChanged {
            do { try checkedAccountCleanup?() }
            catch {
                transactionFailure = .accountClear
                accountRevision += 1
                fixtureIsolation?.recordMutation(kind: .authenticationLogin, result: .failed("account-clear"))
                return .failed(.accountClear)
            }
        }
        if accountChanged,
           let fixtureAccountSuiteName,
           let fixtureAccountDefaults {
            invalidateFixtureAccountState?()
            fixtureAccountDefaults.removePersistentDomain(forName: fixtureAccountSuiteName)
        }
        fixtureToken = apiKey
        isAuthenticated = true
        if accountChanged, currentToken != nil {
            accountRevision += 1
        }
        fixtureIsolation?.recordMutation(
            kind: .authenticationLogin,
            payload: ["tokenSource": "fixture-input"],
            result: .succeeded
        )
        transactionFailure = nil
        return .authenticated(accountChanged: accountChanged && currentToken != nil)
    }

    @discardableResult
    func logout() -> AuthenticationTransactionResult {
        guard !sampleOnly else { return .signedOut }
        defer { retainedSignInCoordinator?.accountDidChange() }
        if let productionManager {
            defer { synchronizeProductionRevision() }
            let result = productionManager.logout {
                try checkedAccountCleanup?()
            }
            isAuthenticated = productionManager.isAuthenticated
            switch result {
            case .signedOut:
                clearProductionAccountState?()
                transactionFailure = nil
            case .failed(let failure):
                if failure == .credentialDelete {
                    // Account persistence is already cleared before credential
                    // deletion is attempted. Invalidate stale async owners even
                    // when the credential remains and sign-out must be retried.
                    clearProductionAccountState?()
                    advanceProductionRevision()
                } else if failure == .accountClear {
                    advanceProductionRevision()
                }
                transactionFailure = failure
            case .authenticated:
                transactionFailure = nil
            }
            return result
        }

        if let failure = fixtureLogoutFailure {
            fixtureLogoutFailure = nil
            transactionFailure = failure
            fixtureIsolation?.recordMutation(
                kind: .authenticationLogout,
                result: .failed(Self.fixtureFailureLabel(failure))
            )
            return .failed(failure)
        }

        do { try checkedAccountCleanup?() }
        catch {
            transactionFailure = .accountClear
            accountRevision += 1
            fixtureIsolation?.recordMutation(kind: .authenticationLogout, result: .failed("account-clear"))
            return .failed(.accountClear)
        }
        fixtureToken = nil
        isAuthenticated = false
        accountRevision += 1
        if let fixtureAccountSuiteName, let fixtureAccountDefaults {
            invalidateFixtureAccountState?()
            fixtureAccountDefaults.removePersistentDomain(forName: fixtureAccountSuiteName)
        }
        fixtureIsolation?.recordMutation(kind: .authenticationLogout, result: .succeeded)
        transactionFailure = nil
        return .signedOut
    }

    func clearTransactionFailure() {
        productionManager?.clearTransactionFailure()
        transactionFailure = nil
    }

    private func advanceProductionRevision() {
        accountRevision = productionAccountRevision?() ?? (accountRevision + 1)
    }

    private func synchronizeProductionRevision() {
        if let productionAccountRevision { accountRevision = productionAccountRevision() }
    }

    private static func fixtureFailureLabel(
        _ failure: AuthenticationTransactionFailure
    ) -> String {
        switch failure {
        case .credentialRead: "credential-read"
        case .accountClear: "account-clear"
        case .credentialSave: "credential-save"
        case .credentialDelete: "credential-delete"
        }
    }
}

enum OpaqueAuthenticationOperation: String, Codable, Equatable, Sendable {
    case signOut
}

struct OpaquePendingAuthenticationIntent: Codable, Equatable, Sendable {
    let id: UUID
    let operation: OpaqueAuthenticationOperation
}

@MainActor
protocol RootSignOutPerforming: AnyObject {
    var isAuthenticated: Bool { get }

    @discardableResult
    func logout() -> AuthenticationTransactionResult

    func clearTransactionFailure()
}

extension AppAuthenticationSession: RootSignOutPerforming {}

@MainActor
protocol PendingAuthenticationIntentStoring: AnyObject {
    func load() -> OpaquePendingAuthenticationIntent?
    func save(_ intent: OpaquePendingAuthenticationIntent)
    func clear()
}

@MainActor
final class InMemoryPendingAuthenticationIntentStore: PendingAuthenticationIntentStoring {
    private var intent: OpaquePendingAuthenticationIntent?

    func load() -> OpaquePendingAuthenticationIntent? { intent }
    func save(_ intent: OpaquePendingAuthenticationIntent) { self.intent = intent }
    func clear() { intent = nil }
}

/// Fixture-only pending intent persistence scoped to the named fixture account suite.
///
/// This intentionally does not reuse the production store type. Fixture roots must be
/// able to reconstruct an interrupted sign-out without admitting a production
/// persistence dependency into the hermetic graph.
@MainActor
final class FixtureRunScopedPendingAuthenticationIntentStore:
    PendingAuthenticationIntentStoring
{
    private static let key = "WaniKani.Fixture.PendingAuthenticationIntent.v1"
    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    func load() -> OpaquePendingAuthenticationIntent? {
        guard let data = defaults.data(forKey: Self.key) else { return nil }
        return try? JSONDecoder().decode(OpaquePendingAuthenticationIntent.self, from: data)
    }

    func save(_ intent: OpaquePendingAuthenticationIntent) {
        defaults.set(try? JSONEncoder().encode(intent), forKey: Self.key)
    }

    func clear() {
        defaults.removeObject(forKey: Self.key)
    }
}

@MainActor
final class UserDefaultsPendingAuthIntentStore: PendingAuthenticationIntentStoring {
    private static let key = "WaniKani.PendingAuthenticationIntent.v1"
    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    func load() -> OpaquePendingAuthenticationIntent? {
        guard let data = defaults.data(forKey: Self.key) else { return nil }
        return try? JSONDecoder().decode(OpaquePendingAuthenticationIntent.self, from: data)
    }

    func save(_ intent: OpaquePendingAuthenticationIntent) {
        defaults.set(try? JSONEncoder().encode(intent), forKey: Self.key)
    }

    func clear() {
        defaults.removeObject(forKey: Self.key)
    }
}

@MainActor
final class RootSignOutRecoveryController: ObservableObject {
    @Published private(set) var presentation: AuthenticationRecoveryPresentation?

    private let authentication: any RootSignOutPerforming
    private let pendingIntentStore: PendingAuthenticationIntentStoring

    init(
        authentication: any RootSignOutPerforming,
        pendingIntentStore: PendingAuthenticationIntentStoring
    ) {
        self.authentication = authentication
        self.pendingIntentStore = pendingIntentStore
        guard authentication.isAuthenticated else {
            pendingIntentStore.clear()
            return
        }
        if pendingIntentStore.load()?.operation == .signOut {
            presentation = AuthenticationRecoveryPresentation(
                operation: .logout,
                title: "Couldn’t Sign Out",
                message: "A previous sign-out attempt did not finish. You are still signed in.",
                retryTitle: "Retry Sign Out"
            )
        }
    }

    @discardableResult
    func requestSignOut() -> Bool {
        handle(authentication.logout())
    }

    @discardableResult
    func retry() -> Bool {
        requestSignOut()
    }

    func cancel() {
        pendingIntentStore.clear()
        authentication.clearTransactionFailure()
        presentation = nil
    }

    /// SwiftUI reports `false` after any alert button. Only the explicit Cancel
    /// action may discard recovery, because Retry can synchronously fail again.
    func updateAlertVisibility(_ isPresented: Bool) {
        _ = isPresented
    }

    @discardableResult
    private func handle(_ result: AuthenticationTransactionResult) -> Bool {
        switch result {
        case .signedOut:
            pendingIntentStore.clear()
            authentication.clearTransactionFailure()
            presentation = nil
            return true
        case .failed(let failure):
            pendingIntentStore.save(OpaquePendingAuthenticationIntent(
                id: UUID(),
                operation: .signOut
            ))
            presentation = AuthenticationRecoveryPresentation(
                operation: .logout,
                title: "Couldn’t Sign Out",
                message: Self.message(for: failure),
                retryTitle: "Retry Sign Out"
            )
            return false
        case .authenticated:
            pendingIntentStore.save(OpaquePendingAuthenticationIntent(
                id: UUID(),
                operation: .signOut
            ))
            presentation = AuthenticationRecoveryPresentation(
                operation: .logout,
                title: "Couldn’t Sign Out",
                message: "The sign-out transaction did not finish. You are still signed in.",
                retryTitle: "Retry Sign Out"
            )
            return false
        }
    }

    private static func message(for failure: AuthenticationTransactionFailure) -> String {
        switch failure {
        case .accountClear:
            "Imiyomi couldn’t clear your account data on this iPhone. You’re still signed in."
        case .credentialDelete:
            "The saved credential could not be removed. You are still signed in."
        case .credentialRead, .credentialSave:
            "The local sign-out transaction could not finish. You are still signed in."
        }
    }
}

/// Mutable only through the explicit local QA control, independent of how many
/// times navigation or foreground callbacks read the permission.
final class FixtureNotificationPermissionControl: @unchecked Sendable {
    private let lock = NSLock()
    private var state: NotificationPermissionState
    private let isolation: FixtureIsolationBoundary

    init(arguments: [String], isolation: FixtureIsolationBoundary) {
        state = arguments.contains("-UITestingNotificationDenied") ? .denied : .authorized
        self.isolation = isolation
    }

    func currentState() -> NotificationPermissionState {
        lock.lock()
        defer { lock.unlock() }
        return state
    }

    @discardableResult
    func toggle() -> NotificationPermissionState {
        lock.lock()
        defer { lock.unlock() }
        state = state == .authorized ? .denied : .authorized
        isolation.recordEvent(FixtureIsolationEvent(
            kind: .fixtureNotificationPermissionChanged,
            resource: state == .authorized ? "authorized" : "denied"
        ))
        return state
    }
}

@MainActor
final class FixtureManualLoadingController: ObservableObject {
    @Published private(set) var didRelease = false
    @Published private(set) var notificationPermissionState: NotificationPermissionState?
    private let notificationPermissionControl: FixtureNotificationPermissionControl?
    private let releaseAction: @MainActor () async -> Void

    init(
        notificationPermissionControl: FixtureNotificationPermissionControl? = nil,
        releaseAction: @escaping @MainActor () async -> Void
    ) {
        self.notificationPermissionControl = notificationPermissionControl
        notificationPermissionState = notificationPermissionControl?.currentState()
        self.releaseAction = releaseAction
    }

    func toggleNotificationPermission() {
        notificationPermissionState = notificationPermissionControl?.toggle()
    }

    func releaseHeldLoads() async {
        await releaseAction()
        didRelease = true
    }
}

#if DEBUG
/// Mount beside the existing fixture release button. It mutates the fake
/// permission source only; entering Notifications still drives the VM refresh.
struct FixturePermissionControlButton: View {
    @ObservedObject var controller: FixtureManualLoadingController

    var body: some View {
        if let state = controller.notificationPermissionState {
            Button("Change fixture notification permission") {
                controller.toggleNotificationPermission()
            }
            .appProminentButtonStyle()
            .accessibilityIdentifier("fixture-toggle-notification-permission")
            .accessibilityValue(state.displayName)
        }
    }
}

#endif

private extension HermeticFixtureLessonQueueReadScript {
    var requiresManualRelease: Bool {
        switch self {
        case .heldSuccess, .heldOfflineOnce, .heldServer503Once,
             .heldRateLimitedPositiveOnce, .heldRateLimitedZeroOnce,
             .heldRateLimitedNegativeOnce, .heldRateLimitedOversizedOnce:
            true
        case .offlineOnce, .offlineTwice, .server503Once, .rateLimitedPositiveOnce,
             .rateLimitedZeroOnce, .rateLimitedNegativeOnce, .rateLimitedOversizedOnce:
            false
        }
    }
}

@MainActor
final class FixtureRunScopedOnboardingProgressStore: OnboardingProgressStoring {
    static let storageKey = "fixtureOnboardingProgress"
    static let corruptionMarkerKey = "fixtureOnboardingProgress.corrupt"

    private let defaults: UserDefaults
    private let initialSnapshot: OnboardingProgressSnapshot
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(defaults: UserDefaults, initialSnapshot: OnboardingProgressSnapshot) {
        self.defaults = defaults
        self.initialSnapshot = initialSnapshot
        guard let stored = defaults.object(forKey: Self.storageKey) else {
            saveSnapshot(initialSnapshot)
            return
        }
        guard let data = stored as? Data,
              (try? decoder.decode(OnboardingProgressSnapshot.self, from: data)) != nil else {
            repairCorruptState()
            return
        }
    }

    func loadSnapshot() -> OnboardingProgressSnapshot? {
        guard let stored = defaults.object(forKey: Self.storageKey) else { return nil }
        guard let data = stored as? Data,
              let snapshot = try? decoder.decode(OnboardingProgressSnapshot.self, from: data) else {
            repairCorruptState()
            return initialSnapshot
        }
        return snapshot
    }

    func saveSnapshot(_ snapshot: OnboardingProgressSnapshot) {
        guard let data = try? encoder.encode(snapshot) else {
            preconditionFailure("Fixture onboarding progress must remain encodable.")
        }
        defaults.set(data, forKey: Self.storageKey)
    }

    private func repairCorruptState() {
        defaults.set(true, forKey: Self.corruptionMarkerKey)
        defaults.removeObject(forKey: Self.storageKey)
        saveSnapshot(initialSnapshot)
    }
}

private struct FixtureAuthenticationFailureScript {
    let loginFailure: AuthenticationTransactionFailure?
    let logoutFailure: AuthenticationTransactionFailure?

    static func resolve(arguments: [String]) -> Self {
        Self(
            loginFailure: failure(
                after: "-FixtureAuthenticationLoginFailureOnce",
                arguments: arguments,
                allowed: [.credentialRead, .accountClear, .credentialSave]
            ),
            logoutFailure: failure(
                after: "-FixtureAuthenticationLogoutFailureOnce",
                arguments: arguments,
                allowed: [.accountClear, .credentialDelete]
            )
        )
    }

    private static func failure(
        after selector: String,
        arguments: [String],
        allowed: [AuthenticationTransactionFailure]
    ) -> AuthenticationTransactionFailure? {
        let matches = arguments.indices.filter { arguments[$0] == selector }
        precondition(matches.count <= 1, "\(selector) may only be supplied once.")
        guard let index = matches.first else { return nil }
        precondition(
            arguments.indices.contains(index + 1),
            "\(selector) requires a failure value."
        )
        let value = arguments[index + 1]
        let parsed: AuthenticationTransactionFailure?
        switch value {
        case "credentialRead": parsed = .credentialRead
        case "accountClear": parsed = .accountClear
        case "credentialSave": parsed = .credentialSave
        case "credentialDelete": parsed = .credentialDelete
        default: parsed = nil
        }
        guard let parsed, allowed.contains(parsed) else {
            preconditionFailure("\(selector) received an unsupported failure value.")
        }
        return parsed
    }
}

#if DEBUG
private enum FixtureTokenValidationFailureScript: String {
    case offline
    case serverError
    case rateLimited

    static func resolve(arguments: [String]) -> Self? {
        let selector = "-FixtureTokenValidatorFailureOnce"
        let matches = arguments.indices.filter { arguments[$0] == selector }
        precondition(matches.count <= 1, "\(selector) may only be supplied once.")
        guard let index = matches.first else { return nil }
        precondition(
            arguments.indices.contains(index + 1),
            "\(selector) requires offline, serverError, or rateLimited."
        )
        guard let script = Self(rawValue: arguments[index + 1]) else {
            preconditionFailure("\(selector) requires offline, serverError, or rateLimited.")
        }
        return script
    }

    var validatorBehavior: UITestAPITokenValidator.Behavior {
        switch self {
        case .offline:
            .offlineOnce
        case .serverError:
            .serverErrorOnce(statusCode: 503)
        case .rateLimited:
            .rateLimitedOnce(retryAfter: 3)
        }
    }
}

private enum FixtureTokenValidationAttemptStoreError: Error {
    case corruptState
}

private actor FixtureRunScopedTokenValidationAttemptStore:
    UITestAPITokenValidationAttemptStoring
{
    private struct Envelope: Codable, Equatable {
        let version: Int
        let scriptID: String
        let consumed: Bool
    }

    private static let version = 1
    private static let transactionLock = NSLock()

    private let defaults: UserDefaults
    private let scriptID: String
    private let storageKey: String
    private let corruptionMarkerKey: String

    init(defaults: UserDefaults, scriptID: String) {
        self.defaults = defaults
        self.scriptID = scriptID
        storageKey = "fixtureTokenValidationAttempt.\(scriptID)"
        corruptionMarkerKey = "\(storageKey).corrupt"
    }

    func consumeFirstAttempt() async throws -> Bool {
        try Self.transactionLock.withLock {
            guard defaults.object(forKey: corruptionMarkerKey) == nil else {
                throw FixtureTokenValidationAttemptStoreError.corruptState
            }
            guard let stored = defaults.object(forKey: storageKey) else {
                let envelope = Envelope(
                    version: Self.version,
                    scriptID: scriptID,
                    consumed: true
                )
                guard let data = try? JSONEncoder().encode(envelope) else {
                    throw FixtureTokenValidationAttemptStoreError.corruptState
                }
                defaults.set(data, forKey: storageKey)
                return true
            }
            guard let data = stored as? Data,
                  let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
                  envelope == Envelope(
                      version: Self.version,
                      scriptID: scriptID,
                      consumed: true
                  ) else {
                defaults.set(true, forKey: corruptionMarkerKey)
                defaults.removeObject(forKey: storageKey)
                throw FixtureTokenValidationAttemptStoreError.corruptState
            }
            return false
        }
    }
}
#endif

enum FixtureAccountScenario: String, CaseIterable, Hashable, Sendable {
    case newUser
    case newUserFirstLessons
    case activeMidLevel
    case reviewPreviewMixed
    case highWorkload
    case emptyQueues
    case lessons
    case reviews
    case burnedSubjects
    case criticalItems
    case loading
    case offline
    case serverError
    case rateLimited
    case submissionFailsOnce
    case submissionResponseLostOnce
    case reviewPersistenceFailsOnce
    case pendingMutation
    case interruptedSession
    case communitySignedOut
    case communityPublicReadUnauthorized
    case communityLoading
    case communityLoaded
    case communityTopicPaged
    case communityEmpty
    case communityOffline
    case communityServerError
    case communityRateLimited
    case communityPermissionDenied
    case communityMalformed

    var legacyScenario: UITestScenario {
        switch self {
        case .newUser, .newUserFirstLessons:
            return .newFreeUser
        case .emptyQueues:
            return .activeMidLevel
        case .lessons:
            return .lessonReadingHierarchy
        case .reviews:
            return .reviewVocabulary
        case .submissionFailsOnce, .submissionResponseLostOnce:
            return .reviewSubmissionRetry
        case .reviewPersistenceFailsOnce:
            return .reviewVocabulary
        case .rateLimited:
            return .reviewRateLimited
        case .loading, .offline, .serverError:
            return .reviewQueueRetry
        case .activeMidLevel, .reviewPreviewMixed, .highWorkload, .burnedSubjects, .criticalItems,
             .pendingMutation, .interruptedSession, .communitySignedOut,
             .communityPublicReadUnauthorized,
             .communityLoading, .communityLoaded, .communityTopicPaged, .communityEmpty,
             .communityOffline,
             .communityServerError, .communityRateLimited, .communityPermissionDenied,
             .communityMalformed:
            return .activeMidLevel
        }
    }

    static func resolve(arguments: [String]) -> FixtureAccountScenario {
        do {
            if let selection = try HermeticFixtureAccountScenarioSelector
                .resolveExplicit(arguments: arguments) {
                guard let scenario = FixtureAccountScenario(rawValue: selection.rawValue) else {
                    fatalError("Fixture account scenario catalogs are inconsistent.")
                }
                return scenario
            }
        } catch {
            // Typed errors contain no raw values, including misplaced credentials.
            fatalError("Invalid -FixtureAccountScenario selection: \(error)")
        }

        if let index = arguments.firstIndex(of: "-UITestScenario"),
           arguments.indices.contains(index + 1),
           let legacy = UITestScenario(rawValue: arguments[index + 1]) {
            switch legacy {
            case .newFreeUser:
                return .newUser
            case .lessonReadingHierarchy:
                return .lessons
            case .reviewVocabulary, .reviewSmallKana, .reviewVerb, .reviewKanjiAlternatives:
                return .reviews
            case .reviewSubmissionRetry:
                return .submissionFailsOnce
            case .reviewRateLimited:
                return .rateLimited
            case .reviewQueueRetry, .subjectRecovery, .progressRecovery:
                return .offline
            case .subjectUnavailable:
                return .activeMidLevel
            case .activeMidLevel:
                return .activeMidLevel
            }
        }

        return .activeMidLevel
    }

    var bootstrapBehavior: FixtureBootstrapBehavior {
        switch self {
        case .loading: .loading
        case .offline: .offline
        case .serverError: .serverError(statusCode: 503)
        case .rateLimited: .rateLimited(retryAfter: 3)
        default: .ready
        }
    }
}

enum FixtureBootstrapBehavior: Equatable, Sendable {
    case ready
    case loading
    case offline
    case serverError(statusCode: Int)
    case rateLimited(retryAfter: Int)
}

enum FixtureAuthenticationStateResolution: Equatable, Sendable {
    case state(HermeticFixtureAuthenticationState)
    case invalid(String)
}

enum FixtureAuthenticationStateResolver {
    private static let selector = "-FixtureAuthenticationState"
    private static let autoReleaseFlag = "-FixtureAuthenticationAutoRelease"
    private static let onboardingFlag = "-FixtureFirstLaunchOnboarding"
    private static let authenticatedFlags = [
        "-FixtureAccountAuthenticated",
        "-UITestingAuthenticated"
    ]
    private static let fixtureOnlyArgumentPrefixes = ["Fixture", "UITest", "UITesting"]
        .map { "-\($0)" }

    static func containsFixtureOnlyArgument(_ arguments: [String]) -> Bool {
        // Fixture selectors must fail toward hermetic composition. An allowlist
        // lets a newly added selector instantiate production authentication,
        // persistence, or transport until the root list is updated.
        arguments.contains { argument in
            fixtureOnlyArgumentPrefixes.contains { argument.hasPrefix($0) }
        }
    }

    static func resolve(arguments: [String]) -> FixtureAuthenticationStateResolution {
        let hasOnboardingFlag = arguments.contains(onboardingFlag)
        let hasAuthenticatedFlag = authenticatedFlags.contains { arguments.contains($0) }
        let selectorCount = arguments.lazy.filter { $0 == selector }.count

        if hasOnboardingFlag && hasAuthenticatedFlag {
            return .invalid("Fixture onboarding and authenticated flags cannot be combined.")
        }
        if selectorCount > 1 {
            return .invalid("The fixture authentication selector may only be provided once.")
        }

        guard let selectorIndex = arguments.firstIndex(of: selector) else {
            if hasOnboardingFlag {
                return .state(.onboarding)
            }
            if hasAuthenticatedFlag {
                return .state(.loaded)
            }
            return .state(.signedOut)
        }

        guard !hasOnboardingFlag, !hasAuthenticatedFlag else {
            return .invalid("The fixture authentication selector cannot be combined with legacy authentication flags.")
        }
        guard arguments.indices.contains(selectorIndex + 1) else {
            return .invalid("The fixture authentication selector requires a state value.")
        }
        let rawValue = arguments[selectorIndex + 1]
        guard let state = HermeticFixtureAuthenticationState(rawValue: rawValue) else {
            return .invalid("The fixture authentication state is not recognized.")
        }
        return .state(state)
    }
}

#if DEBUG
enum FixtureAudioVerificationSelectionError: Error, Equatable, Sendable {
    case duplicateSelector(String)
    case conflictingSelectors([String])
    case lessonRouteRequired(String)
    case extraStudyRouteRequired

    var diagnosticResource: String {
        switch self {
        case .duplicateSelector(let selector):
            return "audio-selector-duplicate:\(selector)"
        case .conflictingSelectors(let selectors):
            return "audio-selector-conflict:\(selectors.joined(separator: ","))"
        case .lessonRouteRequired(let selector):
            return "audio-selector-lesson-route-required:\(selector)"
        case .extraStudyRouteRequired:
            return "audio-selector-extra-study-route-required"
        }
    }
}

enum FixtureAudioVerificationSelection: Equatable {
    case none
    case lesson(LessonPronunciationVerificationScenario)
    case extraStudyFailureOnce

    private static let lessonUnavailable = "-FixtureLessonPronunciationUnavailable"
    private static let lessonFailure = "-FixtureLessonPronunciationFailureOnce"
    private static let extraStudyFailure = "-FixtureExtraStudyAudioFailureOnce"
    private static let selectors = [lessonUnavailable, lessonFailure, extraStudyFailure]

    static func resolve(arguments: [String]) throws -> Self {
        for selector in selectors where arguments.filter({ $0 == selector }).count > 1 {
            throw FixtureAudioVerificationSelectionError.duplicateSelector(selector)
        }

        let selected = selectors.filter(arguments.contains).sorted()
        guard selected.count <= 1 else {
            throw FixtureAudioVerificationSelectionError.conflictingSelectors(selected)
        }
        guard let selector = selected.first else { return .none }

        let isFixtureAccount = arguments.contains("-FixtureAccount")
        let isLessonReplay = arguments.contains("-FixtureLessonPronunciationReplay")
        let isExtraStudyRoute = arguments.contains("-UITesting")
            && arguments.contains("-UITestingInitialExtraStudy")

        switch selector {
        case lessonUnavailable, lessonFailure:
            guard isFixtureAccount, isLessonReplay, !isExtraStudyRoute else {
                throw FixtureAudioVerificationSelectionError.lessonRouteRequired(selector)
            }
            return selector == lessonUnavailable
                ? .lesson(.unavailableUntilRetry)
                : .lesson(.playbackFailureUntilRetry)
        case extraStudyFailure:
            guard isFixtureAccount, isExtraStudyRoute, !isLessonReplay else {
                throw FixtureAudioVerificationSelectionError.extraStudyRouteRequired
            }
            return .extraStudyFailureOnce
        default:
            preconditionFailure("The fixture audio selector catalog is incomplete.")
        }
    }

    var lessonScenario: LessonPronunciationVerificationScenario {
        guard case .lesson(let scenario) = self else { return .live }
        return scenario
    }
}

enum FixtureAudioVerificationRootPreparation {
    @MainActor
    static func resolveAndConstruct<Value>(
        arguments: [String],
        isolation: FixtureIsolationBoundary,
        construct: (FixtureAudioVerificationSelection) -> Value
    ) throws -> (selection: FixtureAudioVerificationSelection, value: Value) {
        do {
            let selection = try FixtureAudioVerificationSelection.resolve(arguments: arguments)
            return (selection, construct(selection))
        } catch let error as FixtureAudioVerificationSelectionError {
            isolation.recordEvent(FixtureIsolationEvent(
                kind: .fixtureSelectorRejected,
                resource: error.diagnosticResource
            ))
            throw error
        }
    }
}
#endif

enum FixtureCachedManifestState: String, CaseIterable, Sendable {
    case fresh
    case stale
    case missing
    case missingTime
    case wrongAccount
    case partial
    case corrupt
    case pendingMutation
    case unreadable

    static func resolve(arguments: [String]) -> Self {
        let selector = "-FixtureCachedManifestState"
        let selectorIndices = arguments.indices.filter { arguments[$0] == selector }
        let hasLegacyMismatch = arguments.contains("-FixtureCachedDataAccountMismatch")
        let hasLegacyUnavailable = arguments.contains("-FixtureCachedDataUnavailable")
        precondition(selectorIndices.count <= 1, "\(selector) may only be supplied once.")
        precondition(
            !(hasLegacyMismatch && hasLegacyUnavailable),
            "Only one legacy cached-data state may be supplied."
        )
        precondition(
            selectorIndices.isEmpty || (!hasLegacyMismatch && !hasLegacyUnavailable),
            "Canonical and legacy cached-data state flags cannot be combined."
        )
        if hasLegacyMismatch { return .wrongAccount }
        if hasLegacyUnavailable { return .missing }
        guard let index = selectorIndices.first else {
            return .fresh
        }
        precondition(
            arguments.indices.contains(index + 1),
            "\(selector) requires a state value."
        )
        guard let state = Self(rawValue: arguments[index + 1]) else {
            preconditionFailure("The fixture cached-manifest state is not recognized.")
        }
        return state
    }
}

enum FixtureExternalHandoffDisposition: Equatable, Sendable {
    case handled
    case discarded
    case rejected

    static func resolve(arguments: [String]) -> FixtureExternalHandoffDisposition {
        let isDiscarded = arguments.contains("-FixtureExternalHandoffDiscarded")
        let isRejected = arguments.contains("-FixtureExternalHandoffRejected")
        precondition(
            !(isDiscarded && isRejected),
            "Fixture external handoff can be discarded or rejected, not both."
        )
        if isRejected { return .rejected }
        if isDiscarded { return .discarded }
        return .handled
    }
}

enum FixtureMutationKind: String, Equatable, Hashable, Sendable {
    case authenticationLogin
    case authenticationLogout
    case settingsSave
    case reviewSubmission
    case pendingReviewSave
    case pendingReviewDelete
    case lessonCompletion
    case lessonSessionSave
    case lessonSessionClear
    case studyMaterialUpdate
    case assignmentResurrection
    case communityCreateTopic
    case communityReply
    case communityEdit
    case communityLike
    case communityBookmark
    case activeReviewQueueUpsert
    case activeReviewQueueDelete
    case activeReviewQueueClear
    case activeReviewQueuePrune
    case pendingReviewPrune
}

enum FixtureMutationResult: Equatable, Sendable {
    case succeeded
    case failed(String)
    case acceptedResponseLost(String)
    case deduplicated
}

struct FixtureMutationRecord: Equatable, Sendable {
    let kind: FixtureMutationKind
    let targetID: String?
    let payload: [String: String]
    let attempt: Int
    let result: FixtureMutationResult
}

enum FixtureIsolationEventKind: Equatable, Sendable {
    case fixtureSelectorRejected
    case linguisticEnrichmentDenied
    case audioPlaybackDenied
    case audioPlaybackFailed
    case externalHandoffDenied
    case remoteArtworkDenied
    case communityTopicPostsRead
    case communitySearchPageRead
    case communityAuthorizationBoundaryDenied
    case communityRevocationBoundaryDenied
    case studyMaterialReconciliation
    case settingsLoadAttempt
    case notificationSettingsRecoveryRecorded
    case fixtureNotificationPermissionChanged
}

struct FixtureIsolationEvent: Equatable, Sendable {
    let kind: FixtureIsolationEventKind
    let subjectID: Int?
    let resource: String?

    init(kind: FixtureIsolationEventKind, subjectID: Int? = nil, resource: String? = nil) {
        self.kind = kind
        self.subjectID = subjectID
        self.resource = resource
    }
}

struct FixtureIsolationSnapshot: Equatable, Sendable {
    let externalRequests: [String]
    let records: [FixtureMutationRecord]
    let events: [FixtureIsolationEvent]
}

/// Locking makes fixture audit writes synchronous so UI authentication actions are
/// deterministic. All mutable fields are accessed only while `lock` is held.
final class FixtureIsolationRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var externalRequests: [String] = []
    private var records: [FixtureMutationRecord] = []
    private var events: [FixtureIsolationEvent] = []
    private var attempts: [String: Int] = [:]

    func recordExternalRequest(_ request: String) {
        lock.lock()
        defer { lock.unlock() }
        externalRequests.append(request)
    }

    func recordMutation(
        kind: FixtureMutationKind,
        targetID: String?,
        payload: [String: String],
        result: FixtureMutationResult
    ) {
        lock.lock()
        defer { lock.unlock() }
        let attemptKey = "\(kind.rawValue):\(targetID ?? "")"
        let attempt = (attempts[attemptKey] ?? 0) + 1
        attempts[attemptKey] = attempt
        records.append(FixtureMutationRecord(
            kind: kind,
            targetID: targetID,
            payload: payload,
            attempt: attempt,
            result: result
        ))
    }

    func recordEvent(_ event: FixtureIsolationEvent) {
        lock.lock()
        defer { lock.unlock() }
        events.append(event)
    }

    func snapshot() -> FixtureIsolationSnapshot {
        lock.lock()
        defer { lock.unlock() }
        return FixtureIsolationSnapshot(
            externalRequests: externalRequests,
            records: records,
            events: events
        )
    }
}

struct DenyAllFixtureNetworkClient: NetworkClient, Sendable {
    let recorder: FixtureIsolationRecorder
    private let admissionLedger: HermeticFixtureRootAdmissionLedger?

    fileprivate init(
        recorder: FixtureIsolationRecorder,
        admissionLedger: HermeticFixtureRootAdmissionLedger?
    ) {
        self.recorder = recorder
        self.admissionLedger = admissionLedger
    }

    func request<T: Decodable>(_ endpoint: Endpoint) async throws -> T {
        let request = "\(endpoint.method.rawValue) \(endpoint.path)"
        NetworkPolicyViolationRecorder.recordCurrentProcessViolation()
        admissionLedger?.recordUnexpectedExternalRequest(request)
        recorder.recordExternalRequest(request)
        throw NetworkError.requestBlockedByPolicy
    }
}

struct FixtureIsolationBoundary: Sendable {
    private let recorder: FixtureIsolationRecorder
    private let admissionLedger: HermeticFixtureRootAdmissionLedger?
    let externalNetworkClient: DenyAllFixtureNetworkClient

    init() {
        self.init(admissionLedger: nil)
    }

    fileprivate init(admissionLedger: HermeticFixtureRootAdmissionLedger?) {
        let recorder = FixtureIsolationRecorder()
        self.recorder = recorder
        self.admissionLedger = admissionLedger
        self.externalNetworkClient = DenyAllFixtureNetworkClient(
            recorder: recorder,
            admissionLedger: admissionLedger
        )
    }

    func recordMutation(
        kind: FixtureMutationKind,
        targetID: String? = nil,
        payload: [String: String] = [:],
        result: FixtureMutationResult
    ) {
        recorder.recordMutation(
            kind: kind,
            targetID: targetID,
            payload: payload,
            result: result
        )
    }

    func recordEvent(_ event: FixtureIsolationEvent) {
        recorder.recordEvent(event)
    }

    func recordUnexpectedExternalRequest(_ request: String) {
        admissionLedger?.recordUnexpectedExternalRequest(request)
        recorder.recordExternalRequest(request)
    }

    func snapshot() -> FixtureIsolationSnapshot {
        recorder.snapshot()
    }
}

@MainActor
final class FixtureNotificationSettingsRecoveryRecorder: NotificationSettingsRecoveryRecording {
    private let isolation: FixtureIsolationBoundary

    init(isolation: FixtureIsolationBoundary) {
        self.isolation = isolation
    }

    func recordFixtureRecovery() {
        isolation.recordEvent(FixtureIsolationEvent(
            kind: .notificationSettingsRecoveryRecorded
        ))
    }
}

#if DEBUG
@MainActor
final class FixtureLinguisticEnrichmentProvider: LinguisticEnrichmentProviding {
    private let isolation: FixtureIsolationBoundary

    init(isolation: FixtureIsolationBoundary) {
        self.isolation = isolation
    }

    func enrich(subject: SubjectSnapshot) async -> EnrichedDetail {
        isolation.recordEvent(FixtureIsolationEvent(
            kind: .linguisticEnrichmentDenied,
            subjectID: subject.id
        ))
        return .empty
    }
}

@MainActor
private final class FixtureDeterministicAudioPlayer: AudioPlayerHandling {
    let finishNotificationObject: AnyObject?
    private let playAction: @MainActor () -> Void
    private let naturalCompletionDelay: Duration?
    private var completionTask: Task<Void, Never>?

    init(
        finishNotificationObject: AnyObject? = nil,
        naturalCompletionDelay: Duration? = nil,
        playAction: @escaping @MainActor () -> Void = {}
    ) {
        self.finishNotificationObject = finishNotificationObject
        self.naturalCompletionDelay = naturalCompletionDelay
        self.playAction = playAction
    }

    func play() {
        completionTask?.cancel()
        playAction()

        guard let naturalCompletionDelay,
              let finishNotificationObject else {
            return
        }

        completionTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: naturalCompletionDelay)
            } catch {
                return
            }
            guard let self, !Task.isCancelled else { return }
            NotificationCenter.default.post(
                name: AVPlayerItem.didPlayToEndTimeNotification,
                object: finishNotificationObject
            )
            self.completionTask = nil
        }
    }

    func pause() {
        completionTask?.cancel()
        completionTask = nil
    }
}

@MainActor
private final class FixtureAudioPlaybackState {
    private var failureOwner: AudioPlaybackOwner?
    private let naturalCompletionDelay: Duration?
    private let isolation: FixtureIsolationBoundary

    init(
        failureOwner: AudioPlaybackOwner?,
        naturalCompletionDelay: Duration?,
        isolation: FixtureIsolationBoundary
    ) {
        self.failureOwner = failureOwner
        self.naturalCompletionDelay = naturalCompletionDelay
        self.isolation = isolation
    }

    func makePlayer(url: URL, owner: AudioPlaybackOwner) -> AudioPlayerHandling {
        let notificationObject = NSObject()
        let shouldFail = failureOwner == owner
        if shouldFail {
            failureOwner = nil
        }
        return FixtureDeterministicAudioPlayer(
            finishNotificationObject: notificationObject,
            naturalCompletionDelay: shouldFail ? nil : naturalCompletionDelay,
            playAction: { [isolation] in
                guard shouldFail else { return }
                isolation.recordEvent(FixtureIsolationEvent(
                    kind: .audioPlaybackFailed,
                    resource: url.lastPathComponent
                ))
                NotificationCenter.default.post(
                    name: AVPlayerItem.failedToPlayToEndTimeNotification,
                    object: notificationObject
                )
            }
        )
    }
}

extension FixtureIsolationBoundary {
    @MainActor
    func makeDeniedAudioService(
        failsFirstLocalPlaybackFor failureOwner: AudioPlaybackOwner? = nil,
        naturalCompletionDelay: Duration? = .seconds(3)
    ) -> AudioPlaybackService {
        let playbackState = FixtureAudioPlaybackState(
            failureOwner: failureOwner,
            naturalCompletionDelay: naturalCompletionDelay,
            isolation: self
        )
        return AudioPlaybackService(
            requestPolicy: .denyAll,
            deniedRequestHandler: { [self] url in
                recordUnexpectedExternalRequest("AUDIO \(url.absoluteString)")
                recordEvent(FixtureIsolationEvent(
                    kind: .audioPlaybackDenied,
                    resource: url.absoluteString
                ))
            },
            playerFactory: { url, owner in
                playbackState.makePlayer(url: url, owner: owner)
            }
        )
    }
}
#endif


@MainActor
private struct AccountOwnedRootBootstrapper: RootAppBootstrapping {
    let account: AccountRuntime

    func bootstrap(apiToken: String, progress: @escaping @MainActor (String) -> Void) async throws {
        try await account.synchronizeRootAccount(apiToken: apiToken, progress: progress)
    }
}

struct FixtureRootAppBootstrapper: RootAppBootstrapping {
    let behavior: FixtureBootstrapBehavior
    let holdsAfterProgress: Bool
    let loadingProgressMessage: String
    let automaticallyReleasesSuspension: Bool

    init(scenario: FixtureAccountScenario) {
        behavior = scenario.bootstrapBehavior
        holdsAfterProgress = false
        loadingProgressMessage = "Loading fixture account..."
        automaticallyReleasesSuspension = false
    }

    init(
        authenticationState: HermeticFixtureAuthenticationState,
        scenario: FixtureAccountScenario,
        automaticallyReleasesSuspension: Bool = false,
        bootstrapBehaviorOverride: FixtureBootstrapBehavior? = nil
    ) {
        self.automaticallyReleasesSuspension = automaticallyReleasesSuspension
        if authenticationState == .verified {
            behavior = .loading
            holdsAfterProgress = true
            loadingProgressMessage = "Fixture token verified. Preparing account data..."
        } else {
            behavior = bootstrapBehaviorOverride ?? scenario.bootstrapBehavior
            holdsAfterProgress = false
            loadingProgressMessage = "Loading fixture account..."
        }
    }

    func bootstrap(
        apiToken _: String,
        progress: @escaping @MainActor (String) -> Void
    ) async throws {
        switch behavior {
        case .loading:
            progress(loadingProgressMessage)
            try await Task.sleep(
                nanoseconds: holdsAfterProgress
                    ? (automaticallyReleasesSuspension ? 8_000_000_000 : UInt64.max)
                    : 8_000_000_000
            )
        case .offline:
            throw NetworkError.noConnection
        case .serverError(let statusCode):
            throw NetworkError.serverError(statusCode: statusCode)
        case .rateLimited(let retryAfter):
            throw NetworkError.rateLimited(retryAfter: retryAfter)
        case .ready:
            progress("Fixture account ready.")
        }
    }
}

@MainActor
struct RootAppRuntime {
    let authentication: AppAuthenticationSession
    let reviewEffectCoordinator: RootReviewAccountEffectCoordinator
    let themeController: ThemeController
    let container: any AppContainerProtocol
    let bootstrapper: any RootAppBootstrapping
    let tokenValidator: any APITokenValidating
    let bootstrapStatus: RootBootstrapStatus
    let isFixture: Bool
    let offlineStudyAvailability: OfflineStudyAvailability
    private let fixtureOfflineReviewEnabled: Bool
    let fixtureIsolation: FixtureIsolationBoundary?
    let notificationSettingsRecoveryRecorder: (any NotificationSettingsRecoveryRecording)?
    let fixtureExternalHandoffDisposition: FixtureExternalHandoffDisposition?
    let fixtureAuthenticationState: HermeticFixtureAuthenticationState?
    let startupPolicy: RootAppStartupPolicy
    let initialLessonContentReplayRequest: LessonContentReplayRequest?
    let initialLessonPronunciationVerificationScenario: LessonPronunciationVerificationScenario
    let onboardingProgressStore: OnboardingProgressStoring
    let subjectNavigationCoordinator: SubjectNavigationRestorationCoordinator
    let subjectNavigationAccountScope: @MainActor () -> String?
    let subjectNavigationCandidates: @MainActor () -> [SubjectNavigationCandidate]
    let cachedContinuationPolicy: @MainActor () -> CachedContinuationPolicy
    let offlineReferenceBrowserAccess: OfflineReferenceBrowserAccess
    let makeOfflineReviewAuthorization: @MainActor () throws -> OfflineReviewAuthorization
    let pendingAuthenticationIntentStore: PendingAuthenticationIntentStoring
    let fixtureManualLoadingController: FixtureManualLoadingController?
    let fixtureScriptSelection: FixtureScriptLaunchSelection?
    let fixtureScriptExecutor: HermeticFixtureScriptExecutor?

    var permitsOfflineReviews: Bool {
        offlineStudyAvailability == .enabled && (!isFixture || fixtureOfflineReviewEnabled)
    }

    @MainActor
    func makeExternalEffectsNetworkClient() -> NetworkClient {
        container.makeExternalEffectsNetworkClient()
    }

    #if DEBUG
    func disposeFixtureState() {
        guard case .fixture(let runID) = container.runtimeDependencyMode,
              let fixtureContainer = container as? UITestDashboardAppContainer else {
            preconditionFailure("Only a fixture runtime can dispose fixture state.")
        }
        fixtureContainer.invalidateSubjectStudyMaterialAccountGeneration()
        fixtureContainer.communityNavigationStorage.revoke()
        Self.disposeFixtureState(runID: runID)
    }
    #endif

    init(
        authentication: AppAuthenticationSession,
        themeController: ThemeController,
        container: any AppContainerProtocol,
        bootstrapper: any RootAppBootstrapping,
        tokenValidator: any APITokenValidating,
        bootstrapStatus: RootBootstrapStatus,
        isFixture: Bool,
        fixtureIsolation: FixtureIsolationBoundary?,
        offlineStudyAvailability: OfflineStudyAvailability = .production,
        fixtureOfflineReviewEnabled: Bool = false,
        notificationSettingsRecoveryRecorder: (any NotificationSettingsRecoveryRecording)? = nil,
        fixtureExternalHandoffDisposition: FixtureExternalHandoffDisposition? = nil,
        fixtureAuthenticationState: HermeticFixtureAuthenticationState? = nil,
        startupPolicy: RootAppStartupPolicy,
        initialLessonContentReplayRequest: LessonContentReplayRequest? = nil,
        initialLessonPronunciationVerificationScenario: LessonPronunciationVerificationScenario = .live,
        onboardingProgressStore: OnboardingProgressStoring,
        subjectNavigationCoordinator: SubjectNavigationRestorationCoordinator? = nil,
        subjectNavigationAccountScope: @escaping @MainActor () -> String? = { nil },
        subjectNavigationCandidates: @escaping @MainActor () -> [SubjectNavigationCandidate] = { [] },
        cachedContinuationPolicy: @escaping @MainActor () -> CachedContinuationPolicy = {
            .unavailable
        },
        pendingAuthenticationIntentStore: PendingAuthenticationIntentStoring,
        offlineReferenceBrowserAccess: OfflineReferenceBrowserAccess? = nil,
        makeOfflineReviewAuthorization: @escaping @MainActor () throws -> OfflineReviewAuthorization = {
            throw OfflineReferenceError.unavailable
        },
        fixtureManualLoadingController: FixtureManualLoadingController? = nil,
        fixtureScriptSelection: FixtureScriptLaunchSelection? = nil,
        fixtureScriptExecutor: HermeticFixtureScriptExecutor? = nil
    ) {
        precondition(
            container.runtimeDependencyMode != .sample && isFixture == container.runtimeDependencyMode.isFixture,
            "Runtime and container dependency modes must match."
        )
        precondition(
            fixtureManualLoadingController == nil || isFixture,
            "Manual loading controls may only be injected into fixture runtimes."
        )
        precondition(
            initialLessonContentReplayRequest == nil || isFixture,
            "An initial Lesson content replay may only be injected into a fixture runtime."
        )
        precondition(
            initialLessonPronunciationVerificationScenario == .live
                || (isFixture && initialLessonContentReplayRequest != nil),
            "A Lesson pronunciation verification state requires a fixture replay."
        )
        precondition(
            (fixtureScriptSelection == nil) == (fixtureScriptExecutor == nil),
            "Fixture script selection and execution capability must be injected together."
        )
        precondition(
            fixtureScriptExecutor == nil || isFixture,
            "Hermetic fixture scripts may only be injected into fixture runtimes."
        )
        self.authentication = authentication
        let reviewEffects = RootReviewAccountEffectCoordinator(container: container)
        reviewEffectCoordinator = reviewEffects
        authentication.reviewEffectCoordinator = reviewEffects
        self.themeController = themeController
        self.container = container
        self.bootstrapper = bootstrapper
        self.tokenValidator = tokenValidator
        self.bootstrapStatus = bootstrapStatus
        self.isFixture = isFixture
        self.offlineStudyAvailability = offlineStudyAvailability
        self.fixtureOfflineReviewEnabled = fixtureOfflineReviewEnabled
        self.fixtureIsolation = fixtureIsolation
        self.notificationSettingsRecoveryRecorder = notificationSettingsRecoveryRecorder
            ?? fixtureIsolation.map(FixtureNotificationSettingsRecoveryRecorder.init)
        self.fixtureExternalHandoffDisposition = fixtureExternalHandoffDisposition
        self.fixtureAuthenticationState = fixtureAuthenticationState
        self.startupPolicy = startupPolicy
        self.initialLessonContentReplayRequest = initialLessonContentReplayRequest
        self.initialLessonPronunciationVerificationScenario =
            initialLessonPronunciationVerificationScenario
        self.onboardingProgressStore = onboardingProgressStore
        self.subjectNavigationCoordinator = subjectNavigationCoordinator
            ?? SubjectNavigationRestorationCoordinator(
                store: InMemorySubjectNavigationRestorationStore()
            )
        self.subjectNavigationAccountScope = subjectNavigationAccountScope
        self.subjectNavigationCandidates = subjectNavigationCandidates
        self.cachedContinuationPolicy = cachedContinuationPolicy
        self.offlineReferenceBrowserAccess = offlineReferenceBrowserAccess ?? .unavailable
        self.makeOfflineReviewAuthorization = makeOfflineReviewAuthorization
        self.pendingAuthenticationIntentStore = pendingAuthenticationIntentStore
        self.fixtureManualLoadingController = fixtureManualLoadingController
        self.fixtureScriptSelection = fixtureScriptSelection
        self.fixtureScriptExecutor = fixtureScriptExecutor
    }

    static func make(
        arguments: [String] = ProcessInfo.processInfo.arguments,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        fixtureReviewOperationalClock: @escaping @Sendable () -> Date = { Date() },
        makeFixtureScriptCapability: @MainActor (String) throws
            -> HermeticFixtureScriptStorageCapability = {
                try .fixtureProcess(accountID: $0)
            },
        makeProductionRuntime: @MainActor () -> RootAppRuntime = { production() }
    ) -> RootAppRuntime {
        let fixtureModeRequested = HermeticFixtureProcessBoundary.isFixtureMode(
            arguments: arguments,
            environment: environment
        )
        precondition(
            !arguments.contains("-FixtureCommunityEditReadback") || fixtureModeRequested,
            "Community edit readback requires hermetic fixture admission."
        )
        precondition(
            !ProductionDependencyConstructionAudit.dedicatedStrictAuditBuildEnabled || fixtureModeRequested,
            "A strict fixture build requires explicit hermetic launch selection."
        )
        #if DEBUG
        if fixtureModeRequested {
            ProductionDependencyConstructionAudit.activateFixtureBoundaryIfNeeded(
                arguments: arguments,
                environment: environment
            )
            HermeticFixtureProcessBoundary.installRawTransportTrapIfNeeded(
                arguments: arguments,
                environment: environment
            )
            return fixture(
                scenario: FixtureAccountScenario.resolve(arguments: arguments),
                arguments: arguments,
                environment: environment,
                reviewOperationalClock: fixtureReviewOperationalClock,
                makeFixtureScriptCapability: makeFixtureScriptCapability
            )
        }
        #else
        if fixtureModeRequested {
            fatalError("Hermetic fixture execution is unavailable in a Release build.")
        }
        #endif
        return makeProductionRuntime()
    }

    static func production() -> RootAppRuntime {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.rootRuntime)
        let account = AccountRuntime.make()
        let reminders = account.studyReminders
        account.session.studyReminders = reminders
        let container = AppContainer(
            apiTokenProvider: { [weak account] in account?.authentication.apiToken },
            accountValidity: { [weak account] in account?.captureAccountValidity() ?? { false } },
            offlineReferenceAuthority: account.offlineReferenceAuthority,
            studyReminders: reminders
        )
        account.session.additionalCleanup = {
            // AccountSessionState has already retired its generation and latched
            // incomplete cleanup before this checked file operation can throw.
            container.invalidateAccountScopedWork()
            try container.clearCommunityNavigationBeforeAccountTransition()
        }

        return RootAppRuntime(
            authentication: .production(
                account.authentication,
                accountRevision: { account.session.revision }
            ),
            themeController: .shared,
            container: container,
            bootstrapper: AccountOwnedRootBootstrapper(account: account),
            tokenValidator: WaniKaniAPITokenValidator(),
            bootstrapStatus: RootBootstrapStatus(),
            isFixture: false,
            fixtureIsolation: nil,
            fixtureExternalHandoffDisposition: nil,
            fixtureAuthenticationState: nil,
            startupPolicy: RootAppStartupPolicy(arguments: ProcessInfo.processInfo.arguments),
            initialLessonContentReplayRequest: nil,
            onboardingProgressStore: UserDefaultsOnboardingProgressStore(defaults: .standard),
            subjectNavigationCoordinator: container.makeSubjectNavigationRestorationCoordinator(),
            subjectNavigationAccountScope: container.subjectNavigationAccountScope,
            subjectNavigationCandidates: container.makeSubjectNavigationCandidates,
            cachedContinuationPolicy: account.rootCachedContinuationPolicy,
            pendingAuthenticationIntentStore:
                makeProductionPendingAuthenticationIntentStore(),
            offlineReferenceBrowserAccess: account.makeOfflineReferenceBrowserAccess(),
            makeOfflineReviewAuthorization: account.makeOfflineReviewAuthorization
        )
    }

    static func makeProductionPendingAuthenticationIntentStore(
        defaults: UserDefaults = .standard
    ) -> UserDefaultsPendingAuthIntentStore {
        UserDefaultsPendingAuthIntentStore(defaults: defaults)
    }

    #if DEBUG
    static func prepareFixtureNamespace(
        scenario: FixtureAccountScenario, arguments: [String], runID: String
    ) throws {
        try UITestDashboardFixture.validateHistoryLessonReplaySelection(
            for: legacyScenario(for: scenario, arguments: arguments),
            fixtureScenario: scenario, arguments: arguments
        )
        if arguments.contains("-FixtureResetPersistentState") {
            disposeFixtureState(runID: runID)
        }
    }

    static func fixture(
        scenario: FixtureAccountScenario,
        arguments: [String],
        environment: [String: String],
        reviewOperationalClock: @escaping @Sendable () -> Date = { Date() },
        makeFixtureScriptCapability: @MainActor (String) throws
            -> HermeticFixtureScriptStorageCapability = {
                try .fixtureProcess(accountID: $0)
            }
    ) -> RootAppRuntime {
        ProductionDependencyConstructionAudit.activateFixtureBoundaryIfNeeded(
            arguments: arguments,
            environment: environment
        )
        HermeticFixtureProcessBoundary.installRawTransportTrapIfNeeded(
            arguments: arguments,
            environment: environment
        )
        do {
            _ = try CommunitySpoilerFixtureSelection.resolve(arguments: arguments, scenario: scenario)
            _ = try CommunityEditingReadbackAdmission.resolve(
                arguments: arguments, scenarioRawValue: scenario.rawValue
            )
        } catch {
            preconditionFailure("Invalid hermetic Community content fixture selection.")
        }
        // Independent UI probes must not share account seeds. Keep the wrapper's
        // process run ID intact for network violation reporting.
        let runID = environment["IMIYOMI_EPHEMERAL_FIXTURE"] == "1"
            ? "ephemeral-\(UUID().uuidString)"
            : sanitizedRunID(environment["WANIKANI_UI_TEST_RUN_ID"])
        let offlineReferenceSelection: FixtureOfflineReferenceSelection
        do {
            offlineReferenceSelection = try FixtureOfflineReferenceSelection.resolve(
                arguments, strictDefault: ProductionDependencyConstructionAudit.dedicatedStrictAuditBuildEnabled)
        } catch { preconditionFailure("Invalid offline reference fixture selection.") }
        do {
            try prepareFixtureNamespace(scenario: scenario, arguments: arguments, runID: runID)
        } catch {
            preconditionFailure("Invalid hermetic History lesson replay fixture selection.")
        }
        let admissionLedger: HermeticFixtureRootAdmissionLedger?
        if ProductionDependencyConstructionAudit.dedicatedStrictAuditBuildEnabled {
            let ledger = HermeticFixtureRootAdmissionLedger(runID: runID)
            HermeticFixtureRootAdmissionRegistry.install(ledger)
            admissionLedger = ledger
        } else {
            admissionLedger = nil
        }
        let isolation = FixtureIsolationBoundary(admissionLedger: admissionLedger)
        let authenticationState: HermeticFixtureAuthenticationState
        switch FixtureAuthenticationStateResolver.resolve(arguments: arguments) {
        case .state(let resolvedState):
            authenticationState = resolvedState
        case .invalid(let message):
            preconditionFailure(message)
        }
        let legacyScenario = legacyScenario(for: scenario, arguments: arguments)
        let fixtureScriptSelection: FixtureScriptLaunchSelection?
        do {
            fixtureScriptSelection = try FixtureScriptLaunchSelection.resolve(
                arguments: arguments
            )
        } catch {
            preconditionFailure("Invalid hermetic fixture script selector: \(error)")
        }
        let fixtureScriptExecutor: HermeticFixtureScriptExecutor?
        if fixtureScriptSelection != nil {
            do {
                fixtureScriptExecutor = .wave85Foundation(
                    capability: try makeFixtureScriptCapability(scenario.rawValue)
                )
            } catch {
                preconditionFailure("Unable to issue hermetic fixture script capability: \(error)")
            }
        } else {
            fixtureScriptExecutor = nil
        }
        let accountSuiteName = "WaniKani.Fixtures.Account.\(runID)"
        guard let accountDefaults = UserDefaults(suiteName: accountSuiteName) else {
            preconditionFailure("Unable to create the isolated fixture account store.")
        }
        let tokenValidationFailureScript = FixtureTokenValidationFailureScript.resolve(
            arguments: arguments
        )
        let tokenValidationBehavior = tokenValidatorBehavior(
            for: authenticationState,
            failureScript: tokenValidationFailureScript
        )
        let tokenValidationAttemptStore: any UITestAPITokenValidationAttemptStoring
        if let tokenValidationFailureScript {
            tokenValidationAttemptStore = FixtureRunScopedTokenValidationAttemptStore(
                defaults: accountDefaults,
                scriptID: tokenValidationFailureScript.rawValue
            )
        } else {
            tokenValidationAttemptStore = InMemoryUITestAPITokenValidationAttemptStore()
        }
        let audioPreparation: (
            selection: FixtureAudioVerificationSelection,
            value: UITestDashboardAppContainer
        )
        do {
            audioPreparation = try FixtureAudioVerificationRootPreparation.resolveAndConstruct(
                arguments: arguments,
                isolation: isolation
            ) { selection in
                UITestDashboardFixture.makeContainer(
                    for: legacyScenario,
                    fixtureScenario: scenario,
                    isolation: isolation,
                    fixtureRunID: runID,
                    arguments: arguments,
                    fixtureScriptSelection: fixtureScriptSelection,
                    fixtureScriptExecutor: fixtureScriptExecutor
                )
            }
        } catch {
            preconditionFailure("Invalid fixture audio verification selection: \(error)")
        }
        let audioVerificationSelection = audioPreparation.selection
        var container = audioPreparation.value
        container.reviewOperationalClock = reviewOperationalClock
        let authenticated = authenticationState == .verified || authenticationState == .loaded
        let authenticationFailureScript = FixtureAuthenticationFailureScript.resolve(
            arguments: arguments
        )
        guard let themeDefaults = UserDefaults(
            suiteName: "WaniKani.Fixtures.Theme.\(runID)"
        ) else {
            preconditionFailure("Unable to create the isolated fixture theme store.")
        }
        let pendingIntentStore = admissionConstruct(
            ledger: admissionLedger,
            surface: .pendingAuthenticationIntent
        ) {
            FixtureRunScopedPendingAuthenticationIntentStore(defaults: accountDefaults)
        }
        let resumesPendingSignOut = pendingIntentStore.load()?.operation == .signOut
        let heldLessonQueueSelector: HermeticFixtureScriptSelector?
        if case .lessonQueueRead(let script) = fixtureScriptSelection?.selector,
           script.requiresManualRelease {
            heldLessonQueueSelector = .lessonQueueRead(script)
        } else {
            heldLessonQueueSelector = nil
        }
        let heldLessonMeaningSourceSelector: HermeticFixtureScriptSelector?
        if case .validation(.lessonMeaningSource, let script) = fixtureScriptSelection?.selector,
           script.gate == .heldUntilReleased {
            heldLessonMeaningSourceSelector = .validation(surface: .lessonMeaningSource, script: script)
        } else {
            heldLessonMeaningSourceSelector = nil
        }
        let heldReadSelector: HermeticFixtureScriptSelector?
        if case .read(let surface, let script) = fixtureScriptSelection?.selector,
           script.gate == .heldUntilReleased,
           Self.rootAdoptedHeldReadSurfaces.contains(surface) {
            heldReadSelector = .read(surface: surface, script: script)
        } else {
            heldReadSelector = nil
        }
        let manualLoadingController: FixtureManualLoadingController?
        if arguments.contains("-FixtureManualLoadingControl"),
           container.settingsLoadGate != nil || container.settingsSaveGate != nil
               || container.notificationPermissionControl != nil
               || container.extraStudyReadGate != nil
               || heldLessonQueueSelector != nil || heldLessonMeaningSourceSelector != nil
               || heldReadSelector != nil {
            manualLoadingController = FixtureManualLoadingController(
                notificationPermissionControl: container.notificationPermissionControl
            ) {
                if let heldLessonQueueSelector, let fixtureScriptExecutor {
                    do {
                        _ = try await fixtureScriptExecutor.release(heldLessonQueueSelector)
                    } catch HermeticFixtureScriptContractError.releaseAlreadyArmed(_) {
                        // A repeated QA tap must not crash or consume another attempt.
                    } catch {
                        preconditionFailure(
                            "Unable to release the selected Lesson queue fixture script."
                        )
                    }
                } else if let heldLessonMeaningSourceSelector, let fixtureScriptExecutor {
                    do {
                        _ = try await fixtureScriptExecutor.release(heldLessonMeaningSourceSelector)
                    } catch HermeticFixtureScriptContractError.releaseAlreadyArmed(_) {
                        // A repeated QA tap must not crash or consume another attempt.
                    } catch {
                        preconditionFailure(
                            "Unable to release the selected Lesson meaning source fixture script."
                        )
                    }
                } else if let heldReadSelector, let fixtureScriptExecutor {
                    do {
                        _ = try await fixtureScriptExecutor.release(heldReadSelector)
                    } catch HermeticFixtureScriptContractError.releaseAlreadyArmed(_) {
                        // A repeated QA tap must not crash or consume another attempt.
                    } catch {
                        preconditionFailure(
                            "Unable to release the selected fixture read script."
                        )
                    }
                } else {
                    await container.settingsLoadGate?.release()
                    await container.extraStudyReadGate?.release()
                }
                await container.settingsSaveGate?.release()
            }
        } else {
            manualLoadingController = nil
        }
        let startupPolicy = RootAppStartupPolicy(arguments: arguments)
        let initialLessonContentReplayRequest = fixtureLessonPronunciationReplayRequest(
            startupPolicy: startupPolicy,
            container: container
        )
        let offlineReferenceOwner = admissionConstruct(
            ledger: admissionLedger, surface: .offlineReferenceBrowser
        ) {
            FixtureOfflineReferenceOwner(runID: runID, selection: offlineReferenceSelection,
                defaults: accountDefaults, subjects: container.browserSubjects)
        }
        let authentication = admissionConstruct(
            ledger: admissionLedger,
            surface: .authentication
        ) {
            AppAuthenticationSession.fixture(
                authenticated: authenticated,
                isolation: isolation,
                admissionLedger: admissionLedger,
                accountSuiteName: accountSuiteName,
                accountDefaults: accountDefaults,
                invalidateAccountState: container.invalidateSubjectStudyMaterialAccountGeneration,
                loginFailure: authenticationFailureScript.loginFailure,
                logoutFailure: resumesPendingSignOut
                    ? nil
                    : authenticationFailureScript.logoutFailure,
                checkedAccountCleanup: {
                    container.studyReminders?.invalidateAccount()
                    try offlineReferenceOwner.revoke()
                    try container.communityNavigationStorage.clear()
                }
            )
        }
        container.studyReminders = admissionConstruct(ledger: admissionLedger, surface: .studyReminders) {
            container.makeStudyReminders { [weak authentication] in
                guard let authentication, authentication.isAuthenticated,
                      let token = authentication.apiToken else { return nil }
                return StudyReminderAccount(scope: CachedAccountIdentityHasher.hash(token),
                    revision: authentication.accountRevision, accessIdentity: "synthetic-current-access")
            }
        }
        let themeController = admissionConstruct(
            ledger: admissionLedger,
            surface: .theme
        ) {
            ThemeController.fixture(userDefaults: themeDefaults, arguments: arguments)
        }
        let bootstrapper: any RootAppBootstrapping = admissionConstruct(
            ledger: admissionLedger,
            surface: .bootstrap
        ) { () -> any RootAppBootstrapping in
            let base = FixtureRootAppBootstrapper(
                authenticationState: authenticationState,
                scenario: scenario,
                automaticallyReleasesSuspension: arguments.contains(
                    "-FixtureAuthenticationAutoRelease"
                ),
                // The admitted account's rate limit belongs to queue start, not
                // account synchronization. Legacy/authentication probes retain
                // the scenario's bootstrap failure without a canonical profile.
                bootstrapBehaviorOverride: container.studyProfile?.accountKind
                    == FixtureAccountScenario.rateLimited.rawValue ? .ready : nil
            )
            if [.reconnect, .warmOffline].contains(offlineReferenceSelection) {
                return FixtureOfflineReferenceBootstrapper(
                    base: base, owner: offlineReferenceOwner, authentication: authentication)
            }
            return base
        }
        let tokenValidator = admissionConstruct(
            ledger: admissionLedger,
            surface: .tokenValidator
        ) {
            UITestAPITokenValidator(
                behavior: tokenValidationBehavior,
                automaticallyReleasesSuspension: arguments.contains(
                    "-FixtureAuthenticationAutoRelease"
                ),
                attemptState: tokenValidationAttemptStore
            )
        }
        let onboardingProgressStore = admissionConstruct(
            ledger: admissionLedger,
            surface: .onboardingProgress
        ) {
            FixtureRunScopedOnboardingProgressStore(
                defaults: accountDefaults,
                initialSnapshot: authenticationState == .onboarding
                    ? .fresh
                    : OnboardingProgressSnapshot(firstLaunchOutcome: .completed)
            )
        }
        let subjectNavigationCoordinator = admissionConstruct(
            ledger: admissionLedger,
            surface: .subjectNavigationCoordinator
        ) {
            container.makeSubjectNavigationRestorationCoordinator()
        }
        let subjectNavigationAccountScope = admissionConstruct(
            ledger: admissionLedger,
            surface: .subjectNavigationAccountScope
        ) {
            container.subjectNavigationAccountScope
        }
        let subjectNavigationCandidates = admissionConstruct(
            ledger: admissionLedger,
            surface: .subjectNavigationCandidates
        ) {
            container.makeSubjectNavigationCandidates
        }
        let cachedContinuationPolicy = admissionConstruct(
            ledger: admissionLedger,
            surface: .cachedContinuationPolicy
        ) {
            container.makeCachedContinuationPolicy
        }
        return RootAppRuntime(
            authentication: authentication,
            themeController: themeController,
            container: container,
            bootstrapper: bootstrapper,
            tokenValidator: tokenValidator,
            bootstrapStatus: RootBootstrapStatus(),
            isFixture: true,
            fixtureIsolation: isolation,
            offlineStudyAvailability: container.offlineStudyAvailability,
            fixtureOfflineReviewEnabled: arguments.contains("-FixtureOfflineReview"),
            fixtureExternalHandoffDisposition: FixtureExternalHandoffDisposition.resolve(
                arguments: arguments
            ),
            fixtureAuthenticationState: authenticationState,
            startupPolicy: startupPolicy,
            initialLessonContentReplayRequest: initialLessonContentReplayRequest,
            initialLessonPronunciationVerificationScenario:
                audioVerificationSelection.lessonScenario,
            onboardingProgressStore: onboardingProgressStore,
            subjectNavigationCoordinator: subjectNavigationCoordinator,
            subjectNavigationAccountScope: subjectNavigationAccountScope,
            subjectNavigationCandidates: subjectNavigationCandidates,
            cachedContinuationPolicy: cachedContinuationPolicy,
            pendingAuthenticationIntentStore: pendingIntentStore,
            offlineReferenceBrowserAccess: offlineReferenceOwner.makeAccess(
                authentication: authentication, policy: cachedContinuationPolicy,
                navigationScope: subjectNavigationAccountScope),
            makeOfflineReviewAuthorization: {
                guard arguments.contains("-FixtureOfflineReview") else { throw OfflineReferenceError.unavailable }
                let revision = authentication.accountRevision
                return {
                    guard authentication.isAuthenticated, authentication.accountRevision == revision else {
                        throw OfflineReferenceError.accountChanged
                    }
                    return 60
                }
            },
            fixtureManualLoadingController: manualLoadingController,
            fixtureScriptSelection: fixtureScriptSelection,
            fixtureScriptExecutor: fixtureScriptExecutor
        )
    }

    func performHermeticFixtureRootAdmission()
        async throws -> HermeticFixtureRootAdmissionEvidence {
        guard ProductionDependencyConstructionAudit.dedicatedStrictAuditBuildEnabled,
              isFixture,
              case .fixture(let runID) = container.runtimeDependencyMode,
              let fixtureContainer = container as? UITestDashboardAppContainer,
              let isolation = fixtureIsolation,
              let ledger = HermeticFixtureRootAdmissionRegistry.ledger(runID: runID) else {
            throw HermeticFixtureRootAdmissionProbeError.unavailable
        }

        try HermeticFixtureRootAdmissionValidator.validateRootSurfaceCatalog(
            identifiers: Set(HermeticFixtureRootAdmissionSurface.allCases.map(\.rawValue))
        )

        func require(
            _ condition: @autoclosure () -> Bool,
            surface: HermeticFixtureRootAdmissionSurface,
            detail: String
        ) throws {
            guard condition() else {
                throw HermeticFixtureRootAdmissionProbeError.unexpectedState(
                    surface: surface.rawValue,
                    detail: detail
                )
            }
        }

        try await ledger.exercise(.authentication) {
            try require(
                authentication.apiToken == "fixture-account-token",
                surface: .authentication,
                detail: "fixture credential was unavailable"
            )
        }
        let fixtureToken = authentication.apiToken ?? ""
        try await ledger.exercise(.onboardingProgress) {
            try require(
                onboardingProgressStore.loadSnapshot() != nil,
                surface: .onboardingProgress,
                detail: "fixture onboarding snapshot was unavailable"
            )
        }
        try await ledger.exercise(.theme) {
            try require(
                ThemeMode(rawValue: themeController.themeMode.rawValue) != nil,
                surface: .theme,
                detail: "fixture theme could not be resolved"
            )
        }
        try await ledger.exercise(.bootstrap) {
            try await bootstrapper.bootstrap(apiToken: fixtureToken) { _ in }
        }
        try await ledger.exercise(.tokenValidator) {
            try await tokenValidator.validate(apiToken: fixtureToken)
        }
        await ledger.exercise(.pendingAuthenticationIntent) {
            _ = pendingAuthenticationIntentStore.load()
        }

        let dashboard = ledger.construct(.dashboard) {
            fixtureContainer.makeDashboardViewModel()
        }
        let reviews = ledger.construct(.reviews) {
            fixtureContainer.makeReviewsViewModel()
        }
        let lessons = ledger.construct(.lessons) {
            fixtureContainer.makeLessonsViewModel()
        }
        let replaySubjects = Array(fixtureContainer.browserSubjects.prefix(2))
        let replaySubjectIDs = replaySubjects.map(\.id)
        let saveReplayPosition: (Int?, [Int]) -> Void = ledger.construct(
            .lessonReplaySavePersistence
        ) {
            { subjectID, orderedSubjectIDs in
                fixtureContainer.saveLessonContentReplayPosition(
                    subjectID: subjectID,
                    orderedSubjectIDs: orderedSubjectIDs
                )
            }
        }
        let restoreReplayPosition: ([Int]) -> Int? = ledger.construct(
            .lessonReplayRestorePersistence
        ) {
            { orderedSubjectIDs in
                fixtureContainer.restoredLessonContentReplaySubjectID(
                    orderedSubjectIDs: orderedSubjectIDs
                )
            }
        }
        if let firstReplaySubjectID = replaySubjectIDs.first {
            await ledger.exercise(.lessonReplaySavePersistence) {
                saveReplayPosition(firstReplaySubjectID, replaySubjectIDs)
            }
            try await ledger.exercise(.lessonReplayRestorePersistence) {
                try require(
                    restoreReplayPosition(replaySubjectIDs) == firstReplaySubjectID,
                    surface: .lessonReplayRestorePersistence,
                    detail: "saved replay position did not restore"
                )
            }
        } else {
            throw HermeticFixtureRootAdmissionProbeError.unexpectedState(
                surface: HermeticFixtureRootAdmissionSurface.lessonContentReplay.rawValue,
                detail: "fixture replay subjects were empty"
            )
        }
        let lessonContentReplay = ledger.construct(.lessonContentReplay) {
            fixtureContainer.makeLessonContentReplayViewModel(
                request: LessonContentReplayRequest(
                    orderedSubjectIDs: replaySubjectIDs,
                    subjects: replaySubjects,
                    restoredSubjectID: restoreReplayPosition(replaySubjectIDs)
                )
            )
        }
        let progress = ledger.construct(.progress) {
            fixtureContainer.makeProgressOverviewViewModel()
        }
        let settings = ledger.construct(.settings) {
            fixtureContainer.makeSettingsHubViewModel()
        }
        let settingsEntitlement: @MainActor () -> WaniKaniEntitlementSourceState? = ledger.construct(
            .settingsEntitlement
        ) {
            fixtureContainer.currentSettingsEntitlementSourceState
        }
        let extraStudy = ledger.construct(.extraStudy) {
            fixtureContainer.makeExtraStudyViewModel()
        }
        let subjectCatalog = ledger.construct(.subjectCatalog) {
            fixtureContainer.makeSubjectCatalogViewModel()
        }
        let subjectSearch = ledger.construct(.subjectSearch) {
            fixtureContainer.makeSubjectSearchViewModel()
        }
        let subjectDetail = ledger.construct(.subjectDetail) {
            fixtureContainer.makeSubjectDetailViewModel(subjectID: 301)
        }
        let communityRepository = ledger.construct(.communityRepository) {
            fixtureContainer.makeCommunityRepository()
        }
        let communityViewModel = ledger.construct(.communityViewModel) {
            fixtureContainer.makeCommunityViewModel()
        }
        let communitySession = ledger.construct(.communitySessionViewModel) {
            fixtureContainer.makeCommunitySessionViewModel()
        }
        let authorizeCommunity: () -> Void = ledger.construct(
            .communityAuthorizationBoundary
        ) {
            { fixtureContainer.handleCommunityAuthorizationBoundary(.minimumNativeParity) }
        }
        let revokeCommunity: () -> Void = ledger.construct(
            .communityRevocationBoundary
        ) {
            { fixtureContainer.handleCommunityRevocationBoundary(.revokeEverywhere) }
        }
        let reviewPresentation = ledger.construct(.reviewPresentation) {
            fixtureContainer.makeReviewPresentationDependencies()
        }
        let audio = ledger.construct(.audioPlayback) {
            fixtureContainer.makeAudioPlaybackService()
        }
        let externalEffectsTransport = ledger.construct(.externalEffectsTransport) {
            fixtureContainer.makeExternalEffectsNetworkClient()
        }

        try await ledger.exercise(.dashboard) {
            await dashboard.load()
            try require(
                dashboard.state == .loaded && dashboard.forecast != nil,
                surface: .dashboard,
                detail: "dashboard did not load fixture data"
            )
        }
        try await ledger.exercise(.reviews) {
            await reviews.prefetchIfNeeded()
            try require(
                reviews.state == .ready && reviews.prompt != nil,
                surface: .reviews,
                detail: "review queue did not become ready"
            )
        }
        try await ledger.exercise(.lessons) {
            await lessons.prefetchIfNeeded()
            try require(
                lessons.state == .studying && lessons.currentSubject != nil,
                surface: .lessons,
                detail: "lesson queue did not enter study"
            )
        }
        try await ledger.exercise(.lessonContentReplay) {
            await lessonContentReplay.load()
            try require(
                lessonContentReplay.isContentReplay
                    && lessonContentReplay.state == .studying
                    && lessonContentReplay.currentSubject?.id == replaySubjectIDs.first,
                surface: .lessonContentReplay,
                detail: "Lesson replay did not restore its first subject"
            )
        }
        try await ledger.exercise(.progress) {
            await progress.load()
            try require(
                progress.state == .loaded && progress.snapshot != nil,
                surface: .progress,
                detail: "progress did not load fixture data"
            )
        }
        try await ledger.exercise(.settings) {
            await settings.load()
            try require(
                settings.isLoaded && settings.usesFixtureIsolatedPersistence,
                surface: .settings,
                detail: "settings did not use fixture persistence"
            )
        }
        try await ledger.exercise(.settingsEntitlement) {
            try require(
                settingsEntitlement() != nil,
                surface: .settingsEntitlement,
                detail: "settings entitlement source was unavailable"
            )
        }
        try await ledger.exercise(.extraStudy) {
            await extraStudy.load(now: UITestDashboardFixture.now)
            try require(
                extraStudy.state == .loaded,
                surface: .extraStudy,
                detail: "Extra Study did not load fixture data"
            )
        }
        try await ledger.exercise(.subjectCatalog) {
            await subjectCatalog.load()
            try require(
                subjectCatalog.state == .loaded && !subjectCatalog.visibleSubjects.isEmpty,
                surface: .subjectCatalog,
                detail: "subject catalog did not load fixture data"
            )
        }
        try await ledger.exercise(.subjectSearch) {
            await subjectSearch.searchImmediately(query: "room")
            try require(
                subjectSearch.state == .loaded && !subjectSearch.results.isEmpty,
                surface: .subjectSearch,
                detail: "subject search did not return fixture data"
            )
            guard let sample = subjectSearch.results.first, let type = SubjectSearchType(rawValue: sample.object) else {
                throw HermeticFixtureRootAdmissionError.missingConstruction([.subjectSearch])
            }
            let filter = SubjectSearchFilter(type: type, level: sample.level)
            subjectSearch.updateFilter(filter)
            await subjectSearch.submitCurrentQuery()
            try require(subjectSearch.submittedFilter == filter
                    && subjectSearch.results.contains(where: { $0.id == sample.id })
                    && subjectSearch.results.allSatisfy({ $0.object == sample.object && $0.level == sample.level }),
                surface: .subjectSearch, detail: "Subject search refinement did not use its saved filter owner")
        }
        try await ledger.exercise(.subjectDetail) {
            await subjectDetail.load()
            try require(
                subjectDetail.state == .loaded && subjectDetail.subject?.id == 301,
                surface: .subjectDetail,
                detail: "subject detail did not load fixture data"
            )
        }
        try await ledger.exercise(.subjectNavigationCoordinator) {
            let accountScope = try requireSubjectNavigationAccountScope()
            _ = try requireSubjectNavigationActivation(accountScope: accountScope)
            subjectNavigationCoordinator.receive(.search(query: "room"))
            try require(
                subjectNavigationCoordinator.state?.root == .search(query: "room"),
                surface: .subjectNavigationCoordinator,
                detail: "subject navigation did not restore search state"
            )
        }
        try await ledger.exercise(.subjectNavigationAccountScope) {
            _ = try requireSubjectNavigationAccountScope()
        }
        try await ledger.exercise(.subjectNavigationCandidates) {
            try require(
                !subjectNavigationCandidates().isEmpty,
                surface: .subjectNavigationCandidates,
                detail: "subject navigation candidates were empty"
            )
        }
        try await ledger.exercise(.cachedContinuationPolicy) {
            try require(
                cachedContinuationPolicy().snapshot != nil,
                surface: .cachedContinuationPolicy,
                detail: "cached continuation fixture snapshot was unavailable"
            )
        }
        try await ledger.exercise(.offlineReferenceBrowser) {
            let reader = try await offlineReferenceBrowserAccess.open()
            let results = try await reader.search(
                query: "Image Fixture", locale: Locale(identifier: "en_US_POSIX"), at: Date())
            let subject = try await reader.subject(id: 9_900_001, at: Date())
            try require(
                results.subjects.contains { $0.id == 9_900_001 } && subject?.characters == nil,
                surface: .offlineReferenceBrowser,
                detail: "Saved reference did not expose its synthetic local definition")
        }
        try await ledger.exercise(.studyReminders) {
            guard let reminders = container.studyReminders, let owner = reminders.currentAccount else {
                throw HermeticFixtureRootAdmissionError.missingConstruction([.studyReminders])
            }
            await reminders.bootstrapSucceeded()
            await settings.setNotificationsEnabled(true)
            let reminderConfiguration = StudyReminderConfiguration(lessonMinuteOfDay: 480,
                quietHoursEnabled: true, quietStartMinuteOfDay: 1_320, quietEndMinuteOfDay: 420,
                minimumReviewCount: 4)
            await settings.setStudyReminderConfiguration(reminderConfiguration)
            let observedAt = fixtureContainer.clock.date
            await reminders.update(StudyReminderInput(lessonCount: 0,
                nextReviewAt: observedAt.addingTimeInterval(3_600), reviewCount: 3, observedAt: observedAt,
                reviewAvailability: [
                    .init(date: observedAt.addingTimeInterval(3_600), count: 3),
                    .init(date: observedAt.addingTimeInterval(7_200), count: 5)
                ]), for: owner)
            try require(reminders.coordinator.status.phase == .scheduled
                    && reminders.coordinator.status.requests.map(\.count) == [5]
                    && settings.savedStudyReminderConfiguration == reminderConfiguration,
                surface: .studyReminders, detail: "Reminder request was not added and read back")
            await settings.setNotificationsEnabled(false)
            try require(reminders.coordinator.status.phase == .disabled
                    && reminders.coordinator.status.requests.isEmpty,
                surface: .studyReminders, detail: "Reminder preference did not cancel requests")
            reminders.invalidateAccount()
            try require(reminders.coordinator.status.phase == .stale,
                surface: .studyReminders, detail: "Reminder owner was not revoked")
        }
        try await ledger.exercise(.communityRepository) {
            let categories = try await communityRepository.fetchCategories()
            try require(
                !categories.isEmpty,
                surface: .communityRepository,
                detail: "Community repository returned no fixture categories"
            )
        }
        try await ledger.exercise(.communityViewModel) {
            await communityViewModel.load()
            try require(
                communityViewModel.state == .loaded(categoryCount: 3, topicCount: 10),
                surface: .communityViewModel,
                detail: "Community view model did not load fixture topics"
            )
        }
        try await ledger.exercise(.communitySessionViewModel) {
            await communitySession.load()
            let operations = await fixtureContainer.communityAuthSessionRecorder.recordedOperations()
            try require(
                operations == [.load],
                surface: .communitySessionViewModel,
                detail: "Community session did not use its fixture recorder"
            )
        }
        try await ledger.exercise(.communityAuthorizationBoundary) {
            let before = isolation.snapshot()
            authorizeCommunity()
            let after = isolation.snapshot()
            try require(
                after.externalRequests == before.externalRequests,
                surface: .communityAuthorizationBoundary,
                detail: "Community authorization boundary attempted external transport"
            )
            try require(
                after.records == before.records,
                surface: .communityAuthorizationBoundary,
                detail: "Community authorization boundary recorded a mutation"
            )
            try require(
                Array(after.events.prefix(before.events.count)) == before.events
                    && Array(after.events.dropFirst(before.events.count)) == [
                        FixtureIsolationEvent(
                            kind: .communityAuthorizationBoundaryDenied,
                            resource: "community.wanikani.com:read,write"
                        )
                    ],
                surface: .communityAuthorizationBoundary,
                detail: "Community authorization boundary did not record the exact denial event"
            )
        }
        try await ledger.exercise(.communityRevocationBoundary) {
            let before = isolation.snapshot()
            revokeCommunity()
            let after = isolation.snapshot()
            try require(
                after.externalRequests == before.externalRequests,
                surface: .communityRevocationBoundary,
                detail: "Community revocation boundary attempted external transport"
            )
            try require(
                after.records == before.records,
                surface: .communityRevocationBoundary,
                detail: "Community revocation boundary recorded a mutation"
            )
            try require(
                Array(after.events.prefix(before.events.count)) == before.events
                    && Array(after.events.dropFirst(before.events.count)) == [
                        FixtureIsolationEvent(
                            kind: .communityRevocationBoundaryDenied,
                            resource: "POST community.wanikani.com/user-api-key/revoke"
                        )
                    ],
                surface: .communityRevocationBoundary,
                detail: "Community revocation boundary did not record the exact denial event"
            )
        }
        try await ledger.exercise(.reviewPresentation) {
            guard let subject = progress.snapshot?.subjects.first else {
                throw HermeticFixtureRootAdmissionProbeError.unexpectedState(
                    surface: HermeticFixtureRootAdmissionSurface.reviewPresentation.rawValue,
                    detail: "progress supplied no subject for presentation enrichment"
                )
            }
            let enrichment = await reviewPresentation.enrichmentProvider.enrich(subject: subject)
            try require(
                enrichment.pitchPatterns.isEmpty && enrichment.strokeOrderSVG == nil,
                surface: .reviewPresentation,
                detail: "fixture presentation attempted production enrichment"
            )
        }
        try await ledger.exercise(.audioPlayback) {
            let localURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("wave91-root-admission-audio.wav")
            audio.play(url: localURL)
            try require(
                audio.isPlaying && audio.currentURL == localURL,
                surface: .audioPlayback,
                detail: "fixture audio did not use its local player"
            )
            audio.stop()
        }
        try await ledger.exercise(.externalEffectsTransport) {
            try require(
                externalEffectsTransport is DenyAllFixtureNetworkClient,
                surface: .externalEffectsTransport,
                detail: "external-effects transport was not deny-all"
            )
        }

        let isolationSnapshot = isolation.snapshot()
        try require(
            isolationSnapshot.externalRequests.isEmpty,
            surface: .externalEffectsTransport,
            detail: "a fixture dependency attempted external transport"
        )
        let evidence = ledger.evidence()
        return try HermeticFixtureRootAdmissionValidator.validate(evidence)
    }

    func hermeticFixtureRootAdmissionEvidenceSnapshot()
        throws -> HermeticFixtureRootAdmissionEvidence {
        guard ProductionDependencyConstructionAudit.dedicatedStrictAuditBuildEnabled,
              isFixture,
              case .fixture(let runID) = container.runtimeDependencyMode,
              let ledger = HermeticFixtureRootAdmissionRegistry.ledger(runID: runID) else {
            throw HermeticFixtureRootAdmissionProbeError.unavailable
        }
        return ledger.evidence()
    }

    private func requireSubjectNavigationAccountScope() throws -> String {
        guard let accountScope = subjectNavigationAccountScope() else {
            throw HermeticFixtureRootAdmissionProbeError.unexpectedState(
                surface: HermeticFixtureRootAdmissionSurface
                    .subjectNavigationAccountScope.rawValue,
                detail: "fixture account scope was unavailable"
            )
        }
        return accountScope
    }

    private func requireSubjectNavigationActivation(
        accountScope: String
    ) throws -> SubjectNavigationActivation {
        guard let state = subjectNavigationCoordinator.activate(accountScope: accountScope) else {
            throw HermeticFixtureRootAdmissionProbeError.unexpectedState(
                surface: HermeticFixtureRootAdmissionSurface
                    .subjectNavigationCoordinator.rawValue,
                detail: "fixture navigation account could not activate"
            )
        }
        return state
    }

    private static func fixtureLessonPronunciationReplayRequest(
        startupPolicy: RootAppStartupPolicy,
        container: UITestDashboardAppContainer
    ) -> LessonContentReplayRequest? {
        guard startupPolicy.presentsLessonPronunciationReplay else { return nil }
        guard let subject = container.lessonQueue.first(where: { $0.subject.id == 102 })?.subject else {
            preconditionFailure("Fixture Lesson pronunciation replay requires subject 102.")
        }
        precondition(
            subject.object == "vocabulary",
            "Fixture Lesson pronunciation replay subject 102 must be vocabulary."
        )
        precondition(
            !subject.pronunciationAudios.isEmpty,
            "Fixture Lesson pronunciation replay subject 102 requires local audio."
        )
        return LessonContentReplayRequest(
            orderedSubjectIDs: [subject.id],
            subjects: [subject],
            restoredSubjectID: subject.id
        )
    }

    private static func tokenValidatorBehavior(
        for state: HermeticFixtureAuthenticationState,
        failureScript: FixtureTokenValidationFailureScript?
    ) -> UITestAPITokenValidator.Behavior {
        if let failureScript {
            precondition(
                state != .invalidToken && state != .verifying,
                "A typed token-validator failure cannot replace invalid-token or suspended verification."
            )
            return failureScript.validatorBehavior
        }
        switch state {
        case .invalidToken:
            return .unauthorized
        case .verifying:
            return .suspended
        case .onboarding, .signedOut, .tokenEntry, .verified, .loaded:
            return .accept
        }
    }

    private static func legacyScenario(
        for scenario: FixtureAccountScenario,
        arguments: [String]
    ) -> UITestScenario {
        if let index = arguments.firstIndex(of: "-UITestScenario"),
           arguments.indices.contains(index + 1),
           let legacy = UITestScenario(rawValue: arguments[index + 1]) {
            return legacy
        }
        return scenario.legacyScenario
    }

    private static func sanitizedRunID(_ value: String?) -> String {
        guard let value,
              !value.isEmpty,
              value.count <= 128,
              value.range(of: "^[A-Za-z0-9._-]+$", options: .regularExpression) != nil else {
            return "ephemeral-\(UUID().uuidString)"
        }
        return value
    }

    private static let rootAdoptedHeldReadSurfaces: Set<HermeticFixtureReadSurface> = [
        .progress,
        .subjectCatalog,
        .subjectSearch,
        .subjectDetailAdjacent,
        .communityFeedRefresh,
        .communityTopicPagination,
        .communitySearch
    ]

    static func disposeFixtureState(runID: String) {
        let sanitized = sanitizedRunID(runID)
        precondition(
            sanitized == runID,
            "Fixture disposal requires an explicit valid run identifier."
        )
        HermeticFixtureRootAdmissionRegistry.remove(runID: runID)
        let referenceDirectory = FixtureOfflineReferenceOwner.directory(runID: runID)
        if FileManager.default.fileExists(atPath: referenceDirectory.path) {
            do { try FileManager.default.removeItem(at: referenceDirectory) } catch {
                preconditionFailure("Unable to clear the exact offline reference fixture namespace.")
            }
        }
        do {
            try CommunityNavigationStorageOwner(
                directoryURL: CommunityNavigationStorageOwner.directory(fixtureRunID: runID)
            ).clear()
        } catch {
            preconditionFailure("Unable to clear the exact fixture Community navigation namespace.")
        }
        for suiteName in [
            "WaniKani.Fixtures.Account.\(runID)",
            "WaniKani.Fixtures.Theme.\(runID)"
        ] {
            UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
        }
        for scenario in FixtureAccountScenario.allCases {
            guard let scope = try? FixtureAccountScope(
                runID: runID,
                accountID: scenario.rawValue
            ) else {
                preconditionFailure("Fixture scenario produced an invalid script account scope.")
            }
            let suiteName = "WaniKani.Fixtures.ScriptState.\(scope.storagePartition)"
            UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
        }
    }

    static func prepareFixtureProcessRelaunch(runID: String) {
        let sanitized = sanitizedRunID(runID)
        precondition(
            sanitized == runID,
            "Fixture relaunch preparation requires an explicit valid run identifier."
        )
        HermeticFixtureRootAdmissionRegistry.remove(runID: runID)
    }
    #endif
}

#if DEBUG
private actor FixtureCommunityReadState {
    private var failedTopicIDs: Set<Int> = []
    private var failedPostTopicIDs: Set<Int> = []
    private var spoilerTopicWasRead = false

    func nextSpoilerReadIsReplacement() -> Bool {
        let wasRead = spoilerTopicWasRead
        spoilerTopicWasRead = true
        return wasRead
    }

    func consumeTopicFailure(id: Int) -> Bool {
        failedTopicIDs.insert(id).inserted
    }

    func consumePostFailure(topicID: Int) -> Bool {
        failedPostTopicIDs.insert(topicID).inserted
    }
}

struct FixtureCommunityRepository:
    CommunityRepositoryProtocol,
    CommunityTopicFilteringRepositoryProtocol,
    CommunityPaginatedSearchRepositoryProtocol,
    CommunityMutationRepositoryProtocol
{
    let scenario: FixtureAccountScenario
    let isolation: FixtureIsolationBoundary
    private let arguments: Set<String>
    private let readState: FixtureCommunityReadState
    private let spoilerSelection: CommunitySpoilerFixtureSelection?
    private let relatedParticipantProfile: CommunityParityFixturePayloads.RelatedParticipantProfile

    init(
        scenario: FixtureAccountScenario,
        isolation: FixtureIsolationBoundary,
        arguments: [String],
        relatedParticipantProfile: CommunityParityFixturePayloads.RelatedParticipantProfile = .baseline
    ) {
        self.scenario = scenario
        self.isolation = isolation
        self.arguments = Set(arguments)
        self.relatedParticipantProfile = relatedParticipantProfile
        readState = FixtureCommunityReadState()
        do {
            spoilerSelection = try CommunitySpoilerFixtureSelection.resolve(
                arguments: arguments, scenario: scenario
            )
        } catch {
            preconditionFailure("Invalid hermetic Community spoiler fixture selection.")
        }
    }

    func fetchCategories() async throws -> [CommunityCategory] {
        try await prepareRead()
        guard scenario != .communityEmpty else { return [] }
        return Self.categories
    }

    func fetchTopics(categoryId: Int?) async throws -> [CommunityTopic] {
        try await prepareRead()
        guard scenario != .communityEmpty else { return [] }
        if let categoryId, categoryId != Self.japaneseLanguageCategoryID {
            return try Self.promotedTopics(categoryID: categoryId)
        }
        return topicsForScenario(Self.latestTopics, includesParityTopic: true)
    }

    func fetchTopicPage(
        feed: CommunityTopicFeed,
        categoryId: Int?,
        continuation: CommunityPageContinuation?
    ) async throws -> CommunityTopicPage {
        try await prepareRead()
        guard scenario != .communityEmpty else {
            return CommunityTopicPage(topics: [], continuation: nil)
        }

        if let categoryId, categoryId != Self.japaneseLanguageCategoryID {
            guard continuation == nil else { throw DiscourseError.invalidResponse }
            return CommunityTopicPage(
                topics: try Self.promotedTopics(categoryID: categoryId),
                continuation: nil
            )
        }

        let pageKey = continuation?.value
        let expectedContinuation = Self.continuation(for: feed, categoryId: categoryId)
        guard pageKey == nil || pageKey == expectedContinuation.value else {
            throw DiscourseError.invalidResponse
        }

        if pageKey != nil {
            return CommunityTopicPage(
                topics: topicsForScenario(Self.additionalTopics(for: feed)),
                continuation: nil
            )
        }

        return CommunityTopicPage(
            topics: topicsForScenario(
                Self.initialTopics(for: feed),
                includesParityTopic: feed == .latest
            ),
            continuation: expectedContinuation
        )
    }

    func searchTopics(query: String) async throws -> [CommunityTopic] {
        try await fetchTopics(categoryId: nil).filter {
            $0.title.localizedCaseInsensitiveContains(query)
        }
    }

    func searchCommunity(
        query: String,
        scope: CommunitySearchScope
    ) async throws -> CommunitySearchResults {
        try await prepareRead()
        return searchResults(query: query, scope: scope)
    }

    func searchCommunityPage(
        request: CommunityAdvancedSearchRequest,
        page: Int
    ) async throws -> CommunitySearchPage {
        isolation.recordEvent(FixtureIsolationEvent(
            kind: .communitySearchPageRead,
            resource: "\(request.query):\(page)"
        ))
        try await prepareRead()
        guard (1...10).contains(page) else { throw DiscourseError.invalidResponse }

        if arguments.contains("-FixtureCommunitySearchPaged"),
           request.scope == .topicsAndPosts {
            guard page <= 3 else { throw DiscourseError.invalidResponse }
            return CommunitySearchPage(
                results: .topicsAndPosts([Self.pagedSearchResult(page: page)]),
                page: page,
                hasMoreResults: page < 3
            )
        }

        guard page == 1 else { throw DiscourseError.invalidResponse }
        return CommunitySearchPage(
            results: searchResults(query: request.composedQuery, scope: request.scope),
            page: 1,
            hasMoreResults: false
        )
    }

    private func searchResults(
        query: String,
        scope: CommunitySearchScope
    ) -> CommunitySearchResults {
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedQuery.isEmpty,
              normalizedQuery != Self.emptySearchQuery else {
            return .empty(for: scope)
        }

        switch scope {
        case .topicsAndPosts:
            return .topicsAndPosts(Self.topicSearchResults.filter { result in
                result.topic.title.localizedCaseInsensitiveContains(normalizedQuery) ||
                    result.excerptHTML?.localizedCaseInsensitiveContains(normalizedQuery) == true ||
                    result.authorUsername?.localizedCaseInsensitiveContains(normalizedQuery) == true
            })
        case .categories:
            return .categories(Self.categorySearchResults.filter { result in
                result.name.localizedCaseInsensitiveContains(normalizedQuery) ||
                    result.description?.localizedCaseInsensitiveContains(normalizedQuery) == true
            })
        case .users:
            return .users(Self.userSearchResults.filter { result in
                result.username.localizedCaseInsensitiveContains(normalizedQuery) ||
                    result.displayName?.localizedCaseInsensitiveContains(normalizedQuery) == true
            })
        }
    }

    func fetchTopic(id: Int) async throws -> CommunityTopicDetail {
        try await prepareRead()
        if let spoilerSelection, id == CommunitySpoilerFixturePayloads.topicID {
            let replacement = spoilerSelection == .reloadOnce
                ? await readState.nextSpoilerReadIsReplacement() : false
            return CommunitySpoilerFixturePayloads.detail(
                topic: Self.topic(for: .latest, index: 3, postsCount: 2),
                isReplacement: replacement
            )
        }
        if arguments.contains("-FixtureCommunityRelatedTopicOfflineOnce"),
           CommunityParityFixturePayloads.relatedTopicIDs.contains(id),
           await readState.consumeTopicFailure(id: id) {
            throw DiscourseError.transport
        }
        if scenario == .communityLoaded, id == CommunityParityFixturePayloads.topicID {
            return CommunityParityFixturePayloads.topicDetail(
                relatedParticipantProfile: relatedParticipantProfile
            )
        }
        if scenario == .communityLoaded,
           let topic = CommunityParityFixturePayloads.topicDetail(
                relatedParticipantProfile: relatedParticipantProfile
           ).relatedTopics.first(
               where: { $0.id == id }
           ) {
            return Self.relatedTopicDetail(topic)
        }
        let canEdit = scenario != .communitySignedOut && scenario != .communityPermissionDenied
        if scenario == .communityTopicPaged, id == Self.pagedTopicID {
            return CommunityTopicDetail(
                topic: Self.pagedTopic,
                posts: [Self.pagedPost(id: Self.pagedPostIDs[0])],
                orderedPostIDs: Self.pagedPostIDs,
                canReply: canEdit,
                canEditMetadata: canEdit
            )
        }
        let topic = Self.topic(id: id)
        return CommunityTopicDetail(
            topic: topic,
            posts: [
                CommunityPost(
                    id: 1,
                    cookedHTML: "<p>Deterministic fixture post.</p>",
                    rawBody: "Deterministic fixture post.",
                    authorUsername: "fixture-user",
                    postNumber: 1,
                    likeCount: 2,
                    canLike: true,
                    isLiked: false,
                    canBookmark: true,
                    isBookmarked: false,
                    canEdit: canEdit
                ),
                CommunityPost(
                    id: 2,
                    cookedHTML: "<p>Deterministic acted fixture post.</p>",
                    rawBody: "Deterministic acted fixture post.",
                    authorUsername: "fixture-helper",
                    postNumber: 2,
                    likeCount: 4,
                    canLike: false,
                    isLiked: true,
                    canBookmark: false,
                    isBookmarked: true,
                    bookmarkID: 90_002,
                    canEdit: canEdit
                )
            ],
            canReply: canEdit,
            canEditMetadata: canEdit
        )
    }

    func fetchTopic(
        id: Int,
        filter: CommunityTopicPostFilter
    ) async throws -> CommunityTopicDetail {
        switch filter {
        case .all:
            return try await fetchTopic(id: id)
        case .topReplies:
            if scenario == .communityLoaded,
               id == 1003,
               spoilerSelection == nil {
                // Declared local projection for writable repeated-topic scenarios;
                // this does not model the live server's reply-ranking algorithm.
                let detail = try await fetchTopic(id: id)
                return CommunityTopicDetail(
                    topic: detail.topic,
                    posts: Array(detail.posts.prefix(1)),
                    orderedPostIDs: detail.orderedPostIDs,
                    canReply: detail.canReply,
                    canEditMetadata: detail.canEditMetadata,
                    relatedTopics: detail.relatedTopics
                )
            }
            try await prepareRead()
            if spoilerSelection != nil, id == CommunitySpoilerFixturePayloads.topicID {
                return CommunitySpoilerFixturePayloads.detail(
                    topic: Self.topic(for: .latest, index: 3, postsCount: 2), filter: .topReplies
                )
            }
            guard scenario == .communityLoaded,
                  id == CommunityParityFixturePayloads.topicID else {
                throw DiscourseError.invalidResponse
            }
            return CommunityParityFixturePayloads.topicDetail(
                filter: .topReplies, relatedParticipantProfile: relatedParticipantProfile
            )
        }
    }

    func fetchTopicPosts(topicID: Int, postIDs: [Int]) async throws -> [CommunityPost] {
        try await prepareRead()
        if scenario == .communityLoaded,
           CommunityParityFixturePayloads.relatedTopicIDs.contains(topicID) {
            if arguments.contains("-FixtureCommunityRelatedPostOfflineOnce"),
               await readState.consumePostFailure(topicID: topicID) {
                throw DiscourseError.transport
            }
            let topic = CommunityParityFixturePayloads.topicDetail(
                relatedParticipantProfile: relatedParticipantProfile
            ).relatedTopics.first {
                $0.id == topicID
            }
            guard let topic else { throw DiscourseError.invalidResponse }
            let available = Dictionary(
                uniqueKeysWithValues: Self.relatedPosts(for: topic).map { ($0.id, $0) }
            )
            guard postIDs.allSatisfy({ available[$0] != nil }) else {
                throw DiscourseError.invalidResponse
            }
            isolation.recordEvent(FixtureIsolationEvent(
                kind: .communityTopicPostsRead,
                resource: "\(topicID):\(postIDs.map(String.init).joined(separator: ","))"
            ))
            return postIDs.compactMap { available[$0] }
        }
        guard scenario == .communityTopicPaged,
              topicID == Self.pagedTopicID,
              Self.pagedPostPages.contains(postIDs) else {
            throw DiscourseError.invalidResponse
        }

        isolation.recordEvent(FixtureIsolationEvent(
            kind: .communityTopicPostsRead,
            resource: "\(topicID):\(postIDs.map(String.init).joined(separator: ","))"
        ))
        return postIDs.map { Self.pagedPost(id: $0) }
    }

    private static func relatedTopicDetail(_ topic: CommunityTopic) -> CommunityTopicDetail {
        let posts = relatedPosts(for: topic)
        return CommunityTopicDetail(
            topic: topic,
            posts: Array(posts.prefix(1)),
            orderedPostIDs: posts.map(\.id),
            canReply: false,
            canEditMetadata: false
        )
    }

    private static func relatedPosts(for topic: CommunityTopic) -> [CommunityPost] {
        (1...max(topic.postsCount, 1)).map { postNumber in
            CommunityPost(
                id: topic.id * 100 + postNumber,
                cookedHTML: "<p>Fixture related post \(postNumber).</p>",
                rawBody: "Fixture related post \(postNumber).",
                authorUsername: postNumber == 1 ? "fixture-author" : "fixture-helper",
                postNumber: postNumber,
                canLike: false,
                canBookmark: false,
                canEdit: false
            )
        }
    }

    func createTopic(title: String, raw: String, categoryId: Int?) async throws -> CommunityTopic {
        let payload = [
            "title": title,
            "raw": raw,
            "categoryID": categoryId.map(String.init) ?? ""
        ]
        try validateWrite(
            kind: .communityCreateTopic,
            targetID: "201",
            payload: payload
        )
        isolation.recordMutation(
            kind: .communityCreateTopic,
            targetID: "201",
            payload: payload,
            result: .succeeded
        )
        return CommunityTopic(id: 201, title: title, postsCount: 1)
    }

    func createReply(topicId: Int, raw: String) async throws {
        let payload = ["raw": raw]
        try validateWrite(kind: .communityReply, targetID: String(topicId), payload: payload)
        isolation.recordMutation(
            kind: .communityReply,
            targetID: String(topicId),
            payload: payload,
            result: .succeeded
        )
    }

    func editPost(postId: Int, raw: String) async throws {
        let payload = ["raw": raw]
        try validateWrite(kind: .communityEdit, targetID: String(postId), payload: payload)
        isolation.recordMutation(
            kind: .communityEdit,
            targetID: String(postId),
            payload: payload,
            result: .succeeded
        )
    }

    func likePost(postId: Int) async throws {
        try validateWrite(kind: .communityLike, targetID: String(postId), payload: [:])
        isolation.recordMutation(
            kind: .communityLike,
            targetID: String(postId),
            result: .succeeded
        )
    }

    func bookmarkPost(postId: Int) async throws {
        try validateWrite(kind: .communityBookmark, targetID: String(postId), payload: [:])
        isolation.recordMutation(
            kind: .communityBookmark,
            targetID: String(postId),
            result: .succeeded
        )
    }

    private func readFailureIfNeeded() throws {
        switch scenario {
        case .communityPublicReadUnauthorized:
            throw DiscourseError.unauthorized
        case .communityPermissionDenied:
            throw DiscourseError.permissionDenied
        case .communityOffline:
            throw DiscourseError.transport
        case .communityServerError:
            throw DiscourseError.server(statusCode: 503)
        case .communityRateLimited:
            throw DiscourseError.rateLimited(retryAfter: 3)
        case .communityMalformed:
            throw DiscourseError.invalidResponse
        default:
            return
        }
    }

    private func prepareRead() async throws {
        if scenario == .communityLoading {
            try await Task.sleep(nanoseconds: 8_000_000_000)
        }
        try readFailureIfNeeded()
    }

    private static let latestTopics = (1...24).map { index in
        topic(for: .latest, index: index)
    }

    private static let japaneseLanguageCategoryID = 1
    private static let studyJournalsCategoryID = 75
    private static let bookClubsCategoryID = 73

    private static let categories = [
        CommunityCategory(
            id: japaneseLanguageCategoryID,
            name: "Japanese Language",
            slug: "japanese-language",
            descriptionText: "Discuss Japanese grammar, reading, and study resources.",
            colorHex: "9D38A7",
            topicCount: 15_214,
            topicsPerWeek: 13,
            catalogTopics: catalogPreviewTopics
        ),
        CommunityCategory(
            id: studyJournalsCategoryID,
            name: "Study Logs",
            slug: "study-log",
            parentCategoryID: japaneseLanguageCategoryID
        ),
        CommunityCategory(
            id: bookClubsCategoryID,
            name: "Book Clubs",
            slug: "book-clubs",
            parentCategoryID: japaneseLanguageCategoryID
        )
    ]

    private static let catalogPreviewTopics = [
        CommunityTopic(
            id: 1_001,
            title: "Fixture latest topic 1",
            postsCount: 25,
            slug: "fixture-latest-topic-1",
            categoryID: japaneseLanguageCategoryID,
            isPinned: true,
            lastPostedAt: Date(timeIntervalSince1970: 1_700_060_000)
        ),
        CommunityTopic(
            id: 1_002,
            title: "Fixture latest topic 2",
            postsCount: 24,
            slug: "fixture-latest-topic-2",
            categoryID: japaneseLanguageCategoryID,
            isClosed: true,
            lastPostedAt: Date(timeIntervalSince1970: 1_700_050_000)
        ),
        CommunityTopic(
            id: 1_003,
            title: "Fixture latest topic 3",
            postsCount: 23,
            slug: "fixture-latest-topic-3",
            categoryID: japaneseLanguageCategoryID,
            lastPostedAt: Date(timeIntervalSince1970: 1_700_040_000)
        )
    ]

    private static let studyJournalTopics = [
        CommunityTopic(
            id: 75_001,
            title: "Active mid-level study journal",
            postsCount: 12,
            slug: "active-mid-level-study-journal",
            categoryID: studyJournalsCategoryID,
            lastPostedAt: Date(timeIntervalSince1970: 1_700_040_000)
        )
    ]

    private static let bookClubTopics = [
        CommunityTopic(
            id: 73_001,
            title: "Intermediate readers book club",
            postsCount: 24,
            slug: "intermediate-readers-book-club",
            categoryID: bookClubsCategoryID,
            lastPostedAt: Date(timeIntervalSince1970: 1_700_050_000)
        )
    ]

    private static func promotedTopics(categoryID: Int) throws -> [CommunityTopic] {
        switch categoryID {
        case studyJournalsCategoryID:
            return studyJournalTopics
        case bookClubsCategoryID:
            return bookClubTopics
        default:
            throw DiscourseError.invalidResponse
        }
    }

    private static let emptySearchQuery = "codex-parity-no-result-20260820"

    private static let topicSearchResults = [
        CommunityTopicPostSearchResult(
            topic: CommunityTopic(
                id: 9_001,
                title: "Dashboard display and review forecast",
                postsCount: 18,
                categoryID: 1,
                createdAt: Date(timeIntervalSince1970: 1_700_010_000),
                lastPostedAt: Date(timeIntervalSince1970: 1_700_020_000),
                viewCount: 420,
                likeCount: 12
            ),
            postID: 90_011,
            postNumber: 4,
            authorUsername: "fixture-reader",
            authorDisplayName: "Fixture Reader",
            categoryName: "WaniKani",
            parentCategoryName: "Japanese Language",
            createdAt: Date(timeIntervalSince1970: 1_700_015_000),
            excerptHTML: "<p>How the dashboard forecast groups upcoming reviews.</p>"
        )
    ]

    private static func pagedSearchResult(page: Int) -> CommunityTopicPostSearchResult {
        CommunityTopicPostSearchResult(
            topic: CommunityTopic(
                id: 91_000 + page,
                title: "Fixture paged search result \(page)",
                postsCount: page,
                categoryID: 1,
                createdAt: Date(timeIntervalSince1970: 1_700_020_000 + TimeInterval(page)),
                lastPostedAt: Date(timeIntervalSince1970: 1_700_030_000 + TimeInterval(page)),
                viewCount: 100 * page,
                likeCount: page
            ),
            postID: 92_000 + page,
            postNumber: page,
            authorUsername: "fixture-reader",
            authorDisplayName: "Fixture Reader",
            categoryName: "WaniKani",
            parentCategoryName: "Japanese Language",
            createdAt: Date(timeIntervalSince1970: 1_700_025_000 + TimeInterval(page)),
            excerptHTML: "<p>Fixture paged Community search page \(page).</p>"
        )
    }

    private static let categorySearchResults = [
        CommunityCategorySearchResult(
            id: 1,
            name: "WaniKani",
            slug: "wanikani",
            description: "Questions and discussion about the WaniKani learning experience.",
            colorHex: "F100A1",
            parentCategoryID: nil
        )
    ]

    private static let userSearchResults = [
        CommunityUserSearchResult(
            id: 9_101,
            username: "koichi-fixture",
            displayName: "Koichi Fixture",
            avatarTemplate: nil
        )
    ]

    private static let pagedTopicID = 1_001
    private static let pagedPostIDs = Array(11_001...11_007)
    private static let pagedPostPages = [Array(11_002...11_006), [11_007]]
    private static let pagedTopic = CommunityTopic(
        id: pagedTopicID,
        title: "Fixture latest topic 1",
        postsCount: pagedPostIDs.count,
        categoryID: 1,
        isPinned: true,
        isClosed: true,
        isSolved: true,
        createdAt: Date(timeIntervalSince1970: 1_700_000_000),
        lastPostedAt: Date(timeIntervalSince1970: 1_700_000_420),
        viewCount: 9_250,
        likeCount: 48
    )

    private func topicsForScenario(
        _ topics: [CommunityTopic],
        includesParityTopic: Bool = false
    ) -> [CommunityTopic] {
        let topics = spoilerSelection == nil ? topics : topics.map { topic in
            topic.id == CommunitySpoilerFixturePayloads.topicID
                ? Self.topic(for: .latest, index: 3, postsCount: 2) : topic
        }
        if scenario == .communityLoaded, includesParityTopic {
            let parityTopic = CommunityParityFixturePayloads.topicDetail().topic
            return [parityTopic] + topics.dropFirst()
        }
        guard scenario == .communityTopicPaged else { return topics }
        return topics.map { $0.id == Self.pagedTopicID ? Self.pagedTopic : $0 }
    }

    private static func pagedPost(id: Int) -> CommunityPost {
        let postNumber = id - 11_000
        let createdAt = Date(timeIntervalSince1970: 1_700_000_000 + Double(postNumber * 60))
        let revisionNumber = postNumber == 1 ? 3 : 1
        return CommunityPost(
            id: id,
            cookedHTML: "<p>Deterministic fixture post \(postNumber).</p>",
            rawBody: "Deterministic fixture post \(postNumber).",
            authorUsername: "fixture-user-\(postNumber)",
            postNumber: postNumber,
            authorDisplayName: "Fixture Author \(postNumber)",
            authorTitle: "Level 12",
            authorTrustLevel: 3,
            revisionNumber: revisionNumber,
            createdAt: createdAt,
            updatedAt: revisionNumber > 1 ? createdAt.addingTimeInterval(120) : createdAt,
            replyCount: postNumber == 1 ? 4 : 0,
            readCount: 119 + postNumber,
            likeCount: 8 - postNumber,
            linkCount: postNumber == 1 ? 2 : 0,
            canLike: postNumber.isMultiple(of: 2) ? false : true,
            isLiked: postNumber.isMultiple(of: 2),
            canBookmark: postNumber.isMultiple(of: 2) ? false : true,
            isBookmarked: postNumber.isMultiple(of: 2),
            bookmarkID: postNumber.isMultiple(of: 2) ? 90_000 + id : nil,
            canEdit: true
        )
    }

    private static func initialTopics(for feed: CommunityTopicFeed) -> [CommunityTopic] {
        switch feed {
        case .latest:
            return Array(latestTopics.prefix(10))
        case .top:
            return (1...10).map { topic(for: feed, index: $0) }
        }
    }

    private static func additionalTopics(for feed: CommunityTopicFeed) -> [CommunityTopic] {
        let overlappingTopic = topic(for: feed, index: 10, postsCount: 99)
        return [overlappingTopic] + (11...24).map { topic(for: feed, index: $0) }
    }

    private static func topic(id: Int) -> CommunityTopic {
        for feed in fixtureFeeds {
            let index = id - idBase(for: feed)
            if (1...24).contains(index) {
                return topic(
                    for: feed,
                    index: index,
                    postsCount: index == 10 ? 99 : nil
                )
            }
        }
        return CommunityTopic(id: id, title: "Fixture study log", postsCount: 2)
    }

    private static let fixtureFeeds: [CommunityTopicFeed] = [
        .latest,
        .top(.daily),
        .top(.weekly),
        .top(.monthly),
        .top(.quarterly),
        .top(.yearly),
        .top(.all)
    ]

    private static func topic(
        for feed: CommunityTopicFeed,
        index: Int,
        postsCount: Int? = nil
    ) -> CommunityTopic {
        let topicID = idBase(for: feed) + index
        let createdAt = Date(timeIntervalSince1970: 1_700_000_000 + Double(index * 3_600))
        let lastPostedAt = createdAt.addingTimeInterval(Double((25 - min(index, 24)) * 900))
        return CommunityTopic(
            id: topicID,
            title: "\(titlePrefix(for: feed)) \(index)",
            postsCount: postsCount ?? max(2, 26 - index),
            slug: "\(slugPrefix(for: feed))-\(index)",
            categoryID: japaneseLanguageCategoryID,
            isPinned: index == 1,
            isClosed: index == 2,
            isSolved: index == 3,
            createdAt: createdAt,
            lastPostedAt: lastPostedAt,
            viewCount: 1_200 + index * 137,
            likeCount: 4 + index,
            participants: [
                CommunityTopicParticipant(
                    userID: topicID * 10 + 1,
                    username: "fixture-author-\(index)",
                    displayName: "Fixture Author \(index)",
                    isLatestPoster: false
                ),
                CommunityTopicParticipant(
                    userID: topicID * 10 + 2,
                    username: "fixture-reader-\(index)",
                    displayName: "Fixture Reader \(index)",
                    isLatestPoster: true
                )
            ],
            excerptHTML: "<p>Deterministic discussion summary for fixture topic \(index).</p>"
        )
    }

    private static func idBase(for feed: CommunityTopicFeed) -> Int {
        switch feed {
        case .latest:
            return 1_000
        case .top(.daily):
            return 2_000
        case .top(.weekly):
            return 3_000
        case .top(.monthly):
            return 4_000
        case .top(.quarterly):
            return 5_000
        case .top(.yearly):
            return 6_000
        case .top(.all):
            return 7_000
        }
    }

    private static func titlePrefix(for feed: CommunityTopicFeed) -> String {
        switch feed {
        case .latest:
            return "Fixture latest topic"
        case .top(let period):
            return "Fixture \(period.rawValue) top topic"
        }
    }

    private static func slugPrefix(for feed: CommunityTopicFeed) -> String {
        switch feed {
        case .latest:
            return "fixture-latest-topic"
        case .top(let period):
            return "fixture-\(period.rawValue)-top-topic"
        }
    }

    private static func continuation(
        for feed: CommunityTopicFeed,
        categoryId: Int?
    ) -> CommunityPageContinuation {
        let feedValue: String
        switch feed {
        case .latest:
            feedValue = "latest"
        case .top(let period):
            feedValue = "top-\(period.rawValue)"
        }
        let categoryValue = categoryId.map(String.init) ?? "all"
        return CommunityPageContinuation(
            value: "/fixture/community/\(feedValue)/\(categoryValue)?page=2"
        )
    }

    private func writeFailureIfNeeded() throws {
        switch scenario {
        case .communitySignedOut:
            throw DiscourseError.unauthorized
        case .communityPublicReadUnauthorized:
            return
        case .communityPermissionDenied:
            throw DiscourseError.permissionDenied
        default:
            try readFailureIfNeeded()
        }
    }

    private func validateWrite(
        kind: FixtureMutationKind,
        targetID: String?,
        payload: [String: String]
    ) throws {
        do {
            try writeFailureIfNeeded()
        } catch {
            isolation.recordMutation(
                kind: kind,
                targetID: targetID,
                payload: payload,
                result: .failed(Self.failureCode(error))
            )
            throw error
        }
    }

    private static func failureCode(_ error: Error) -> String {
        switch error {
        case DiscourseError.unauthorized:
            return "unauthorized"
        case DiscourseError.permissionDenied:
            return "permissionDenied"
        case DiscourseError.transport:
            return "offline"
        case DiscourseError.server(let statusCode):
            return "server:\(statusCode)"
        case DiscourseError.rateLimited(let retryAfter):
            return "rateLimited:\(retryAfter)"
        default:
            return "unknown"
        }
    }
}
#endif
