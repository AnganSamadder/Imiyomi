import Foundation

/// Mirrors the root's named account-profile selectors.
///
/// This name mirror is not proof that every route or transient state is wired.
/// `HermeticFixtureParityContract` independently describes the required route,
/// read-failure, mutation, and persistence dimensions.
public enum HermeticFixtureScenario: String, CaseIterable, Codable, Sendable {
    case newUser
    /// Synthetic first-lessons behavior; official content and initial order are unprovided.
    case newUserFirstLessons
    case activeMidLevel
    /// Small versioned synthetic account with radical, kanji, and vocabulary reviews.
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

    /// User-visible behaviors this scenario must make reachable.
    public var requirements: Set<HermeticFixtureRequirement> {
        switch self {
        case .newUser:
            [.newUserAccount, .emptyQueues]
        case .newUserFirstLessons:
            [.newUserAccount, .lessonQueue]
        case .activeMidLevel:
            [.activeAccount]
        case .reviewPreviewMixed:
            [.activeAccount, .reviewQueue, .relaunchRestoration]
        case .highWorkload:
            [.activeAccount, .highWorkload]
        case .emptyQueues:
            [.activeAccount, .emptyQueues]
        case .lessons:
            [.activeAccount, .lessonQueue]
        case .reviews:
            [.activeAccount, .reviewQueue]
        case .burnedSubjects:
            [.activeAccount, .burnedSubjects]
        case .criticalItems:
            [.activeAccount, .criticalItems]
        case .loading:
            [.loading]
        case .offline:
            [.offline, .cachedData]
        case .serverError:
            [.serverError, .cachedData]
        case .rateLimited:
            [.rateLimited]
        case .submissionFailsOnce:
            [.reviewQueue, .submissionFailsOnce]
        case .submissionResponseLostOnce:
            [.reviewQueue, .ambiguousSubmission, .relaunchRestoration]
        case .reviewPersistenceFailsOnce:
            [.reviewQueue, .localPersistenceFailure]
        case .pendingMutation:
            [.reviewQueue, .pendingMutation, .relaunchRestoration]
        case .interruptedSession:
            [.lessonQueue, .reviewQueue, .relaunchRestoration]
        case .communitySignedOut:
            [.community, .signedOut]
        case .communityPublicReadUnauthorized:
            [.community, .unauthorized]
        case .communityLoading:
            [.community, .loading]
        case .communityLoaded:
            [.community, .loaded]
        case .communityTopicPaged:
            [.community, .pagination]
        case .communityEmpty:
            [.community, .emptyContent]
        case .communityOffline:
            [.community, .offline, .cachedData]
        case .communityServerError:
            [.community, .serverError, .cachedData]
        case .communityRateLimited:
            [.community, .rateLimited]
        case .communityPermissionDenied:
            [.community, .permissionDenied]
        case .communityMalformed:
            [.community, .malformedData, .cachedData]
        }
    }

    /// Community access selection for scenarios whose session state is part of the profile.
    ///
    /// A signed-out Community session does not imply that public reads fail. Root
    /// composition must apply this access profile independently from any explicit
    /// read-failure selector.
    public var communityAccessScenario: HermeticCommunityFixtureAccessScenario? {
        switch self {
        case .communitySignedOut:
            .signedOutPublicReads
        case .communityPublicReadUnauthorized:
            .publicReadUnauthorized
        default:
            nil
        }
    }
}

/// Named Community fixture combinations whose session and public-read axes stay independent.
public enum HermeticCommunityFixtureAccessScenario:
    String, CaseIterable, Codable, Hashable, Sendable
{
    /// Public topics remain locally readable while every signed-out mutation is denied.
    case signedOutPublicReads
    /// Public reads return a local HTTP 401 independently of fixture session availability.
    case publicReadUnauthorized

    /// Closed dependency and behavior selection for this named fixture state.
    public var composition: HermeticCommunityFixtureAccessComposition {
        switch self {
        case .signedOutPublicReads:
            HermeticCommunityFixtureAccessComposition(
                sessionAuthentication: .signedOut,
                publicRead: .serveLocalFixtureContent,
                mutationAccess: .deniedSignedOut
            )
        case .publicReadUnauthorized:
            HermeticCommunityFixtureAccessComposition(
                sessionAuthentication: .localFixtureCredential,
                publicRead: .httpUnauthorized401,
                mutationAccess: .localFixtureRecorderOnly
            )
        }
    }
}

/// Authentication material available to a Community fixture composition.
public enum HermeticCommunityFixtureSessionAuthentication: Equatable, Sendable {
    /// No Community mutation credential is available.
    case signedOut
    /// A non-secret, local credential supplied by the fixture session recorder.
    case localFixtureCredential
}

/// Result staged by a Community public-read fixture before repository mapping.
public enum HermeticCommunityFixturePublicRead: Equatable, Sendable {
    /// Return deterministic local topic and post data.
    case serveLocalFixtureContent
    /// Return a deterministic HTTP 401 equivalent without reaching transport.
    case httpUnauthorized401
}

/// Only safe mutation boundary exposed by a Community fixture composition.
public enum HermeticCommunityFixtureMutationAccess: Equatable, Sendable {
    /// Reject the action locally because no mutation session exists.
    case deniedSignedOut
    /// Route the action only to the local fixture mutation recorder.
    case localFixtureRecorderOnly
}

/// Closed Community fixture composition with no production credential or transport option.
public struct HermeticCommunityFixtureAccessComposition: Equatable, Sendable {
    /// Session authority used only for Community mutations.
    public let sessionAuthentication: HermeticCommunityFixtureSessionAuthentication
    /// Read result selected independently from mutation session authority.
    public let publicRead: HermeticCommunityFixturePublicRead
    /// Local-only mutation boundary for the selected session state.
    public let mutationAccess: HermeticCommunityFixtureMutationAccess

    /// Fixture composition always denies external URL loading.
    public let networkRequestPolicy: NetworkRequestPolicy = .denyAll

    fileprivate init(
        sessionAuthentication: HermeticCommunityFixtureSessionAuthentication,
        publicRead: HermeticCommunityFixturePublicRead,
        mutationAccess: HermeticCommunityFixtureMutationAccess
    ) {
        self.sessionAuthentication = sessionAuthentication
        self.publicRead = publicRead
        self.mutationAccess = mutationAccess
    }
}

/// Stable behavioral dimensions represented by the hermetic scenario catalog.
public enum HermeticFixtureRequirement: String, Codable, Hashable, Sendable {
    case newUserAccount
    case activeAccount
    case highWorkload
    case emptyQueues
    case lessonQueue
    case reviewQueue
    case burnedSubjects
    case criticalItems
    case loading
    case loaded
    case offline
    case serverError
    case rateLimited
    case cachedData
    case submissionFailsOnce
    case ambiguousSubmission
    case localPersistenceFailure
    case pendingMutation
    case relaunchRestoration
    case community
    case signedOut
    case unauthorized
    case pagination
    case emptyContent
    case permissionDenied
    case malformedData
}

/// A user-visible route whose fixture states must be independently exercisable.
public enum HermeticFixtureRoute: String, CaseIterable, Codable, Hashable, Sendable {
    case authentication
    case dashboard
    case lessons
    case reviews
    case subjects
    case progress
    case extraStudy
    case settings
    case community
}

/// Orthogonal read states; these are not inferred from one account-profile name.
public enum HermeticFixtureReadState: String, CaseIterable, Codable, Hashable, Sendable {
    case loaded
    case empty
    case loading
    case offline
    case serverError
    case rateLimited
    case staleCache
    case malformed
    case signedOut
    case unauthorized
    case permissionDenied
    case interrupted
}

/// Authentication states that must be directly selectable without a production session.
public enum HermeticFixtureAuthenticationState: String, CaseIterable, Codable, Hashable, Sendable {
    case onboarding
    case signedOut
    case tokenEntry
    case invalidToken
    case verifying
    case verified
    case loaded
}

/// Server-like writes that may use the generic fixture mutation ledger through adapters.
public enum HermeticFixtureMutationCapability: String, CaseIterable, Codable, Hashable, Sendable {
    case lessonCompletion
    case reviewSubmission
    case studyMaterialUpdate
    case assignmentResurrection
    case communityCreateTopic
    case communityEditTopic
    case communityReply
    case communityEditPost
    case communityLike
    case communityBookmark
}

/// Transport and reconciliation scripts required independently per mutation capability.
public enum HermeticFixtureMutationScript: String, CaseIterable, Codable, Hashable, Sendable {
    case accepted
    case preAcceptanceFailsOnce
    case acceptedResponseLostOnce
    case rateLimitedOnce
    case permissionDenied
    case reconciliationAccepted
    case reconciliationNotAccepted
    case reconciliationUnknown
}

/// Local persistence surfaces with distinct interruption and corruption behavior.
public enum HermeticFixturePersistenceSurface: String, CaseIterable, Codable, Hashable, Sendable {
    case lessonSession
    case reviewSession
    case extraStudySession
    case pendingReviewQueue
    case communityDraft
    case mutationLedger
}

/// Persistence scripts required independently from network mutation outcomes.
public enum HermeticFixturePersistenceState: String, CaseIterable, Codable, Hashable, Sendable {
    case clean
    case pending
    case interruptedRelaunch
    case writeFailsOnce
    case corrupted
}

/// Acceptance contract for future root fixture wiring.
///
/// The contract records what must be reachable; it deliberately does not claim
/// the root currently implements each combination.
public struct HermeticFixtureParityContract: Sendable {
    public let authenticationStates: Set<HermeticFixtureAuthenticationState>
    public let readStatesByRoute: [HermeticFixtureRoute: Set<HermeticFixtureReadState>]
    public let mutationScriptsByCapability:
        [HermeticFixtureMutationCapability: Set<HermeticFixtureMutationScript>]
    public let persistenceStatesBySurface:
        [HermeticFixturePersistenceSurface: Set<HermeticFixturePersistenceState>]

    public static let required = HermeticFixtureParityContract(
        authenticationStates: Set(HermeticFixtureAuthenticationState.allCases),
        readStatesByRoute: [
            .authentication: [.loaded, .loading, .offline, .serverError, .rateLimited],
            .dashboard: [.loaded, .empty, .loading, .offline, .serverError, .rateLimited, .staleCache],
            .lessons: [.loaded, .empty, .loading, .offline, .serverError, .rateLimited, .interrupted],
            .reviews: [.loaded, .empty, .loading, .offline, .serverError, .rateLimited, .interrupted],
            .subjects: [.loaded, .empty, .loading, .offline, .serverError, .staleCache, .malformed],
            .progress: [.loaded, .empty, .loading, .offline, .serverError, .staleCache],
            .extraStudy: [
                .loaded, .empty, .loading, .offline, .serverError, .rateLimited,
                .staleCache, .interrupted
            ],
            .settings: [
                .loaded, .loading, .offline, .serverError, .rateLimited,
                .staleCache, .permissionDenied
            ],
            .community: [
                .loaded, .empty, .loading, .offline, .serverError, .rateLimited,
                .staleCache, .malformed, .signedOut, .unauthorized, .permissionDenied
            ]
        ],
        mutationScriptsByCapability: [
            .lessonCompletion: [
                .accepted, .preAcceptanceFailsOnce, .acceptedResponseLostOnce,
                .reconciliationAccepted, .reconciliationNotAccepted, .reconciliationUnknown
            ],
            .reviewSubmission: [
                .accepted, .preAcceptanceFailsOnce, .acceptedResponseLostOnce, .rateLimitedOnce,
                .reconciliationAccepted, .reconciliationNotAccepted, .reconciliationUnknown
            ],
            .studyMaterialUpdate: [
                .accepted, .preAcceptanceFailsOnce, .acceptedResponseLostOnce,
                .rateLimitedOnce, .reconciliationAccepted, .reconciliationNotAccepted,
                .reconciliationUnknown
            ],
            .assignmentResurrection: [.accepted, .preAcceptanceFailsOnce, .rateLimitedOnce],
            .communityCreateTopic: [
                .accepted, .preAcceptanceFailsOnce, .acceptedResponseLostOnce,
                .rateLimitedOnce, .permissionDenied,
                .reconciliationAccepted, .reconciliationNotAccepted, .reconciliationUnknown
            ],
            .communityEditTopic: [
                .accepted, .preAcceptanceFailsOnce, .acceptedResponseLostOnce,
                .rateLimitedOnce, .permissionDenied, .reconciliationAccepted,
                .reconciliationNotAccepted, .reconciliationUnknown
            ],
            .communityReply: [
                .accepted, .preAcceptanceFailsOnce, .acceptedResponseLostOnce, .rateLimitedOnce,
                .permissionDenied, .reconciliationAccepted, .reconciliationNotAccepted,
                .reconciliationUnknown
            ],
            .communityEditPost: [
                .accepted, .preAcceptanceFailsOnce, .acceptedResponseLostOnce,
                .rateLimitedOnce, .permissionDenied, .reconciliationAccepted,
                .reconciliationNotAccepted, .reconciliationUnknown
            ],
            .communityLike: [
                .accepted, .preAcceptanceFailsOnce, .acceptedResponseLostOnce, .rateLimitedOnce,
                .permissionDenied, .reconciliationAccepted, .reconciliationNotAccepted,
                .reconciliationUnknown
            ],
            .communityBookmark: [
                .accepted, .preAcceptanceFailsOnce, .acceptedResponseLostOnce, .rateLimitedOnce,
                .permissionDenied, .reconciliationAccepted, .reconciliationNotAccepted,
                .reconciliationUnknown
            ]
        ],
        persistenceStatesBySurface: [
            .lessonSession: [.clean, .interruptedRelaunch, .writeFailsOnce, .corrupted],
            .reviewSession: [.clean, .interruptedRelaunch, .writeFailsOnce, .corrupted],
            .extraStudySession: [.clean, .pending, .interruptedRelaunch, .writeFailsOnce, .corrupted],
            .pendingReviewQueue: [.clean, .pending, .interruptedRelaunch, .corrupted],
            .communityDraft: [.clean, .pending, .interruptedRelaunch, .corrupted],
            .mutationLedger: [.clean, .pending, .interruptedRelaunch, .writeFailsOnce, .corrupted]
        ]
    )

    public init(
        authenticationStates: Set<HermeticFixtureAuthenticationState>,
        readStatesByRoute: [HermeticFixtureRoute: Set<HermeticFixtureReadState>],
        mutationScriptsByCapability:
            [HermeticFixtureMutationCapability: Set<HermeticFixtureMutationScript>],
        persistenceStatesBySurface:
            [HermeticFixturePersistenceSurface: Set<HermeticFixturePersistenceState>]
    ) {
        self.authenticationStates = authenticationStates
        self.readStatesByRoute = readStatesByRoute
        self.mutationScriptsByCapability = mutationScriptsByCapability
        self.persistenceStatesBySurface = persistenceStatesBySurface
    }
}

/// One external request rejected by the fixture-only transport.
public struct HermeticFixtureBlockedRequest: Equatable, Sendable {
    public let method: String
    public let path: String

    public init(method: String, path: String) {
        self.method = method
        self.path = path
    }
}

/// Actor-isolated evidence that a fixture dependency attempted external transport.
public actor HermeticFixtureTransportAudit {
    private var requests: [HermeticFixtureBlockedRequest] = []

    public init() {}

    func record(_ request: HermeticFixtureBlockedRequest) {
        requests.append(request)
    }

    public func blockedRequests() -> [HermeticFixtureBlockedRequest] {
        requests
    }
}

/// A network client that has no underlying URL session and rejects every request.
///
/// Fixture factories should inject this concrete dependency anywhere a network
/// protocol is unavoidable. It records the violation before throwing, and cannot
/// be configured to authenticate or forward traffic.
public struct HermeticFixtureNetworkClient: NetworkClient, Sendable {
    private let audit: HermeticFixtureTransportAudit

    public init(audit: HermeticFixtureTransportAudit) {
        self.audit = audit
    }

    public func request<T: Decodable>(_ endpoint: Endpoint) async throws -> T {
        await audit.record(HermeticFixtureBlockedRequest(
            method: endpoint.method.rawValue,
            path: endpoint.path
        ))
        NetworkPolicyViolationRecorder.recordCurrentProcessViolation()
        throw NetworkError.requestBlockedByPolicy
    }
}

/// A non-secret identity used to partition fixture state by run and local account.
public struct FixtureAccountScope: Codable, Equatable, Hashable, Sendable {
    public let runID: String
    public let accountID: String

    public init(runID: String, accountID: String) throws {
        guard Self.isValid(runID), Self.isValid(accountID) else {
            throw FixtureAccountScopeError.invalidIdentifier
        }
        self.runID = runID
        self.accountID = accountID
    }

    public var storagePartition: String {
        // Length prefixes keep component boundaries unambiguous even though a
        // valid identifier may itself contain separators such as a period.
        "r\(runID.utf8.count):\(runID)|a\(accountID.utf8.count):\(accountID)"
    }

    private static func isValid(_ value: String) -> Bool {
        !value.isEmpty &&
            value.count <= 128 &&
            value.range(of: "^[A-Za-z0-9._-]+$", options: .regularExpression) != nil
    }
}

public enum FixtureAccountScopeError: Error, Equatable, Sendable {
    case invalidIdentifier
}

/// Immutable mutation identity and payload plus its durable recovery state.
public struct FixtureMutationReceipt: Codable, Equatable, Sendable {
    public let id: String
    public let kind: String
    public let targetID: String?
    public let payload: [String: String]
    public let createdAt: Date
    public internal(set) var dispatchCount: Int
    public internal(set) var state: FixtureMutationReceiptState

    public init(
        id: String,
        kind: String,
        targetID: String? = nil,
        payload: [String: String],
        createdAt: Date,
        dispatchCount: Int = 1,
        state: FixtureMutationReceiptState = .pending
    ) {
        self.id = id
        self.kind = kind
        self.targetID = targetID
        self.payload = payload
        self.createdAt = createdAt
        self.dispatchCount = dispatchCount
        self.state = state
    }
}

/// Durable outcome semantics for a locally recorded fixture mutation.
public enum FixtureMutationReceiptState: Codable, Equatable, Sendable {
    case pending
    case retryable(reason: String)
    case rateLimited(retryAt: Date)
    case ambiguous
    case accepted(reference: String?)
    case rejected(reason: String)
}

/// Result of a read-only check for an ambiguous server-like fixture mutation.
public enum FixtureMutationReconciliationOutcome: Equatable, Sendable {
    case accepted(reference: String?)
    case notAccepted(reason: String)
    case unknown
}

/// The only safe action for a durable fixture mutation at a point in time.
public enum FixtureMutationRecoveryDirective: Equatable, Sendable {
    case awaitOutcome
    case wait(until: Date)
    case retryExact
    case reconcile
    case finished
}

public enum FixtureMutationLedgerError: Error, Equatable, Sendable {
    case invalidReceipt
    case identityConflict(id: String)
    case receiptNotFound(id: String)
    case alreadyPending(id: String)
    case retryNotReady(id: String, retryAt: Date)
    case reconciliationRequired(id: String)
    case terminalReceipt(id: String)
    case invalidTransition(id: String)
    case corruptLedger(quarantineKey: String)
}

/// Storage keys for one account-scoped mutation ledger and its corruption guard.
public struct FixtureMutationLedgerStorageKeys: Equatable, Sendable {
    public let active: String
    public let quarantine: String
    public let corruptionMarker: String
}

/// All ledger instances share this process-wide critical section. UserDefaults
/// only makes individual value replacement atomic; serializing the whole
/// read-modify-write transaction prevents two actors for one scope from losing
/// each other's receipts.
private final class FixtureMutationLedgerCriticalSection: @unchecked Sendable {
    private let lock = NSLock()

    func sync<Value>(_ operation: () throws -> Value) rethrows -> Value {
        lock.lock()
        defer { lock.unlock() }
        return try operation()
    }
}

/// Account-scoped, atomic-Codable fixture mutation persistence for server-like writes.
///
/// A malformed ledger is quarantined and leaves a durable corruption marker.
/// Dispatch stays blocked across reconstruction until a caller performs the
/// explicit reset operation, so corrupted evidence can never become a blind retry.
/// Feature adapters may use this for lesson completion, study-material updates,
/// or resurrection. It must not replace local settings, theme, audio/preferences,
/// drafts, session checkpoints, pending local queues, notifications, sign-out, or
/// stronger feature-owned Review and Community ledgers.
public actor UserDefaultsFixtureMutationLedger {
    private struct Envelope: Codable, Equatable {
        let version: Int
        let scope: FixtureAccountScope
        var receipts: [FixtureMutationReceipt]
    }

    private static let version = 1
    private static let storageCoordination = FixtureMutationLedgerCriticalSection()

    private let defaults: UserDefaults
    private let scope: FixtureAccountScope
    public nonisolated let storageKeys: FixtureMutationLedgerStorageKeys

    public init(
        defaults: UserDefaults,
        scope: FixtureAccountScope,
        namespace: String = "WaniKani.Fixture.MutationLedger.v1"
    ) {
        self.defaults = defaults
        self.scope = scope
        let active = "\(namespace).\(scope.storagePartition)"
        self.storageKeys = FixtureMutationLedgerStorageKeys(
            active: active,
            quarantine: "\(active).quarantine",
            corruptionMarker: "\(active).corrupt"
        )
    }

    public func receipts() throws -> [FixtureMutationReceipt] {
        try Self.storageCoordination.sync {
            try loadEnvelope().receipts.sorted(by: Self.receiptOrder)
        }
    }

    @discardableResult
    public func register(_ receipt: FixtureMutationReceipt) throws -> FixtureMutationReceipt {
        guard !receipt.id.isEmpty,
              !receipt.kind.isEmpty else {
            throw FixtureMutationLedgerError.invalidReceipt
        }
        return try Self.storageCoordination.sync {
            var envelope = try loadEnvelope()
            if let existing = envelope.receipts.first(where: { $0.id == receipt.id }) {
                guard Self.hasSameImmutableIdentity(existing, receipt) else {
                    throw FixtureMutationLedgerError.identityConflict(id: receipt.id)
                }
                return existing
            }
            guard receipt.dispatchCount == 1, receipt.state == .pending else {
                throw FixtureMutationLedgerError.invalidReceipt
            }
            envelope.receipts.append(receipt)
            try persist(envelope)
            return receipt
        }
    }

    public func recordOutcome(
        _ state: FixtureMutationReceiptState,
        for id: String
    ) throws {
        guard state != .pending else {
            throw FixtureMutationLedgerError.invalidTransition(id: id)
        }
        try Self.storageCoordination.sync {
            var envelope = try loadEnvelope()
            guard let index = envelope.receipts.firstIndex(where: { $0.id == id }) else {
                throw FixtureMutationLedgerError.receiptNotFound(id: id)
            }
            let current = envelope.receipts[index].state
            guard Self.canTransition(from: current, to: state) else {
                if current == state { return }
                throw FixtureMutationLedgerError.invalidTransition(id: id)
            }
            envelope.receipts[index].state = state
            try persist(envelope)
        }
    }

    public func recoveryDirective(
        for id: String,
        now: Date
    ) throws -> FixtureMutationRecoveryDirective {
        try Self.storageCoordination.sync {
            let envelope = try loadEnvelope()
            guard let receipt = envelope.receipts.first(where: { $0.id == id }) else {
                throw FixtureMutationLedgerError.receiptNotFound(id: id)
            }
            return Self.recoveryDirective(for: receipt.state, now: now)
        }
    }

    /// Applies one authoritative read result without redispatching the mutation.
    @discardableResult
    public func reconcile(
        id: String,
        outcome: FixtureMutationReconciliationOutcome
    ) throws -> FixtureMutationReceipt {
        try Self.storageCoordination.sync {
            var envelope = try loadEnvelope()
            guard let index = envelope.receipts.firstIndex(where: { $0.id == id }) else {
                throw FixtureMutationLedgerError.receiptNotFound(id: id)
            }
            guard envelope.receipts[index].state == .ambiguous else {
                throw FixtureMutationLedgerError.invalidTransition(id: id)
            }
            switch outcome {
            case .accepted(let reference):
                envelope.receipts[index].state = .accepted(reference: reference)
                try persist(envelope)
            case .notAccepted(let reason):
                envelope.receipts[index].state = .retryable(reason: reason)
                try persist(envelope)
            case .unknown:
                break
            }
            return envelope.receipts[index]
        }
    }

    /// Records a repeat dispatch while preserving the original identity and payload.
    public func redispatch(id: String, now: Date) throws -> FixtureMutationReceipt {
        try Self.storageCoordination.sync {
            var envelope = try loadEnvelope()
            guard let index = envelope.receipts.firstIndex(where: { $0.id == id }) else {
                throw FixtureMutationLedgerError.receiptNotFound(id: id)
            }
            let receipt = envelope.receipts[index]
            switch Self.recoveryDirective(for: receipt.state, now: now) {
            case .retryExact:
                envelope.receipts[index].dispatchCount += 1
                envelope.receipts[index].state = .pending
                try persist(envelope)
                return envelope.receipts[index]
            case .wait(let retryAt):
                throw FixtureMutationLedgerError.retryNotReady(id: id, retryAt: retryAt)
            case .reconcile:
                throw FixtureMutationLedgerError.reconciliationRequired(id: id)
            case .awaitOutcome:
                throw FixtureMutationLedgerError.alreadyPending(id: id)
            case .finished:
                throw FixtureMutationLedgerError.terminalReceipt(id: id)
            }
        }
    }

    /// Clears quarantined evidence only after an explicit test-harness decision.
    public func resetCorruptedLedger() {
        Self.storageCoordination.sync {
            defaults.removeObject(forKey: storageKeys.active)
            defaults.removeObject(forKey: storageKeys.quarantine)
            defaults.removeObject(forKey: storageKeys.corruptionMarker)
        }
    }

    private func loadEnvelope() throws -> Envelope {
        if defaults.object(forKey: storageKeys.corruptionMarker) != nil {
            throw FixtureMutationLedgerError.corruptLedger(
                quarantineKey: storageKeys.quarantine
            )
        }
        guard let storedValue = defaults.object(forKey: storageKeys.active) else {
            return Envelope(version: Self.version, scope: scope, receipts: [])
        }
        guard let data = storedValue as? Data else {
            // Do not persist the unexpected value itself because it may contain
            // sensitive or user-authored content. Its type is sufficient audit
            // evidence while the marker keeps every reconstruction fail-closed.
            let evidence = Data(
                "Unexpected UserDefaults type: \(String(reflecting: type(of: storedValue)))"
                    .utf8
            )
            quarantine(evidence)
            throw FixtureMutationLedgerError.corruptLedger(
                quarantineKey: storageKeys.quarantine
            )
        }
        do {
            let envelope = try JSONDecoder().decode(Envelope.self, from: data)
            guard envelope.version == Self.version, envelope.scope == scope else {
                throw FixtureMutationLedgerError.corruptLedger(
                    quarantineKey: storageKeys.quarantine
                )
            }
            return envelope
        } catch {
            quarantine(data)
            throw FixtureMutationLedgerError.corruptLedger(
                quarantineKey: storageKeys.quarantine
            )
        }
    }

    private func quarantine(_ evidence: Data) {
        // Write quarantine and marker before clearing the active value. A
        // process interruption at any point therefore remains fail-closed.
        defaults.set(evidence, forKey: storageKeys.quarantine)
        defaults.set(true, forKey: storageKeys.corruptionMarker)
        defaults.removeObject(forKey: storageKeys.active)
    }

    private func persist(_ envelope: Envelope) throws {
        let data: Data
        do {
            data = try JSONEncoder().encode(envelope)
            _ = try JSONDecoder().decode(Envelope.self, from: data)
        } catch {
            throw FixtureMutationLedgerError.corruptLedger(
                quarantineKey: storageKeys.quarantine
            )
        }
        // UserDefaults replaces this one Codable value atomically from readers'
        // perspective; no receipt is spread across independently written keys.
        defaults.set(data, forKey: storageKeys.active)
    }

    private static func recoveryDirective(
        for state: FixtureMutationReceiptState,
        now: Date
    ) -> FixtureMutationRecoveryDirective {
        switch state {
        case .pending:
            .awaitOutcome
        case .retryable:
            .retryExact
        case .rateLimited(let retryAt):
            now < retryAt ? .wait(until: retryAt) : .retryExact
        case .ambiguous:
            .reconcile
        case .accepted, .rejected:
            .finished
        }
    }

    private static func canTransition(
        from current: FixtureMutationReceiptState,
        to next: FixtureMutationReceiptState
    ) -> Bool {
        switch (current, next) {
        case (.pending, _):
            true
        case (.ambiguous, .accepted), (.ambiguous, .rejected):
            true
        default:
            false
        }
    }

    private static func hasSameImmutableIdentity(
        _ lhs: FixtureMutationReceipt,
        _ rhs: FixtureMutationReceipt
    ) -> Bool {
        lhs.id == rhs.id &&
            lhs.kind == rhs.kind &&
            lhs.targetID == rhs.targetID &&
            lhs.payload == rhs.payload &&
            lhs.createdAt == rhs.createdAt
    }

    private static func receiptOrder(
        _ lhs: FixtureMutationReceipt,
        _ rhs: FixtureMutationReceipt
    ) -> Bool {
        if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
        return lhs.id < rhs.id
    }
}
