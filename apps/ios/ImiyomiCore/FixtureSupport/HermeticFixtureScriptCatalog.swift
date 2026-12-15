import Foundation

/// A deterministic local failure that never reaches external transport.
public enum HermeticFixtureTransientFailure: Codable, Equatable, Hashable, Sendable {
    case offline
    case serverUnavailable(statusCode: Int)
    case rateLimited(retryAfterSeconds: Int)

    fileprivate var isValid: Bool {
        switch self {
        case .offline:
            true
        case .serverUnavailable(let statusCode):
            (500...599).contains(statusCode)
        case .rateLimited(let retryAfterSeconds):
            retryAfterSeconds > 0
        }
    }

    fileprivate var stableIdentifier: String {
        switch self {
        case .offline:
            "offline"
        case .serverUnavailable(let statusCode):
            "server-\(statusCode)"
        case .rateLimited(let retryAfterSeconds):
            "rate-limit-\(retryAfterSeconds)"
        }
    }
}

/// The point in a read lifecycle where a deterministic script applies.
public enum HermeticFixtureReadPhase: String, Codable, CaseIterable, Hashable, Sendable {
    case initial
    case refresh
}

/// Whether a local read completes immediately or waits for an explicit fixture release.
public enum HermeticFixtureReadGate: String, Codable, CaseIterable, Hashable, Sendable {
    case immediate
    case heldUntilReleased
}

/// The locally generated result sequence for a fixture read.
public enum HermeticFixtureReadOutcome: Codable, Equatable, Hashable, Sendable {
    case succeeds
    case failsOnce(HermeticFixtureTransientFailure)

    fileprivate var isValid: Bool {
        switch self {
        case .succeeds:
            true
        case .failsOnce(let failure):
            failure.isValid
        }
    }

    fileprivate var stableIdentifier: String {
        switch self {
        case .succeeds:
            "success"
        case .failsOnce(let failure):
            "fail-once-\(failure.stableIdentifier)"
        }
    }
}

/// The data visible while a fixture read is waiting or fails.
public enum HermeticFixtureReadDataPolicy: String, Codable, CaseIterable, Hashable, Sendable {
    case noPriorData
    case retainLoadedData
}

/// A root-owned read family that needs independent manual staging.
public enum HermeticFixtureReadSurface: String, Codable, CaseIterable, Hashable, Sendable {
    case dashboardPriority
    case progress
    case lessonStudyMaterial
    case subjectCatalog
    case subjectSearch
    case subjectDetailAdjacent
    case subjectDetailStudyMaterial
    case subjectDetailPatterns
    case subjectDetailProgress
    case subjectDetailStatistics
    case settingsFreshness
    case communityFeedRefresh
    case communityCategoryRefresh
    case communitySearch
    case communityTopic
    case communityTopicPagination
    case communityPostPagination
    case communityLoadedContent
}

public enum HermeticFixtureScriptContractError: Error, Equatable, Sendable {
    case invalidTransientFailure
    case initialReadCannotRetainLoadedData
    case duplicateScriptIdentity(String)
    case corruptRunState
    case fixtureModeRequired
    case fixtureBoundaryInactive
    case missingFixtureRunID
    case fixtureStorageUnavailable
    case unsupportedSelector(String)
    case releaseRequiresHeldSelector(String)
    case releaseAlreadyArmed(String)
    case firstRequestHoldAlreadyReserved(String)
    case repeatedResponseLostDispatchForbidden(String)
    case responseLostVerificationRequiresDispatch(String)
    case fixtureScopeMismatch
    case unsupportedLessonInitialSessionCapability(String)
    case invalidLessonInitialSessionState
    case lessonInitialSessionConfirmationNotPrepared
    case lessonInitialSessionDurableConfirmationMissing
    case lessonInitialSessionSnapshotMismatch
    case lessonFixtureSessionStoreCorrupt
    case lessonFixtureSessionStoreMissing
    case lessonFixtureSessionStoreContentVersionMismatch
    case lessonFixtureSessionStoreSnapshotMismatch
}

/// One orthogonal read script. Phase, gate, outcome, and retention never imply one another.
public struct HermeticFixtureReadScript: Codable, Equatable, Hashable, Sendable {
    public let phase: HermeticFixtureReadPhase
    public let gate: HermeticFixtureReadGate
    public let outcome: HermeticFixtureReadOutcome
    public let dataPolicy: HermeticFixtureReadDataPolicy

    public init(
        phase: HermeticFixtureReadPhase,
        gate: HermeticFixtureReadGate,
        outcome: HermeticFixtureReadOutcome,
        dataPolicy: HermeticFixtureReadDataPolicy
    ) throws {
        guard outcome.isValid else {
            throw HermeticFixtureScriptContractError.invalidTransientFailure
        }
        guard phase == .refresh || dataPolicy == .noPriorData else {
            throw HermeticFixtureScriptContractError.initialReadCannotRetainLoadedData
        }
        self.phase = phase
        self.gate = gate
        self.outcome = outcome
        self.dataPolicy = dataPolicy
    }

    fileprivate var isValid: Bool {
        outcome.isValid && (phase == .refresh || dataPolicy == .noPriorData)
    }

    fileprivate var stableIdentifier: String {
        [phase.rawValue, gate.rawValue, outcome.stableIdentifier, dataPolicy.rawValue]
            .joined(separator: ".")
    }
}

/// A read-only decision boundary staged by the hermetic platform.
public enum HermeticFixtureValidationSurface: String, Codable, CaseIterable, Hashable, Sendable {
    case authenticationToken
    case lessonMeaningSource
    case lessonCompletionStatus
}

/// A validation result whose domain-specific meaning is interpreted by its typed surface.
public enum HermeticFixtureValidationResult: String, Codable, CaseIterable, Hashable, Sendable {
    case accepted
    case rejected
    case unknown
}

/// The deterministic sequence emitted by a validation script.
public enum HermeticFixtureValidationOutcome: Codable, Equatable, Hashable, Sendable {
    case resolves(HermeticFixtureValidationResult)
    case failsOnce(
        HermeticFixtureTransientFailure,
        then: HermeticFixtureValidationResult
    )

    fileprivate var isValid: Bool {
        switch self {
        case .resolves:
            true
        case .failsOnce(let failure, _):
            failure.isValid
        }
    }

    fileprivate var stableIdentifier: String {
        switch self {
        case .resolves(let result):
            "resolves-\(result.rawValue)"
        case .failsOnce(let failure, let result):
            "fail-once-\(failure.stableIdentifier)-then-\(result.rawValue)"
        }
    }
}

/// A validation script whose timing is independent from its eventual result.
public struct HermeticFixtureValidationScript: Codable, Equatable, Hashable, Sendable {
    public let gate: HermeticFixtureReadGate
    public let outcome: HermeticFixtureValidationOutcome

    public init(
        gate: HermeticFixtureReadGate,
        outcome: HermeticFixtureValidationOutcome
    ) throws {
        guard outcome.isValid else {
            throw HermeticFixtureScriptContractError.invalidTransientFailure
        }
        self.gate = gate
        self.outcome = outcome
    }

    fileprivate var isValid: Bool {
        outcome.isValid
    }

    fileprivate var stableIdentifier: String {
        "\(gate.rawValue).\(outcome.stableIdentifier)"
    }
}

/// Deterministic notification-authorization journeys requested for Settings QA.
public enum HermeticFixtureNotificationLifecycleScript:
    String, Codable, CaseIterable, Hashable, Sendable
{
    case notRequested
    case requestFailsOnceThenAuthorized
    case authorizedThenRevoked
    case revokedThenRecovered
}

/// A Community authentication-session store operation; payloads and credentials are excluded.
public enum HermeticFixtureSessionStoreOperation:
    String, Codable, CaseIterable, Hashable, Sendable
{
    case load
    case save
    case delete
    case accountClear
}

/// The local result sequence for one authentication-session store operation.
public enum HermeticFixtureSessionStoreOutcome: String, Codable, CaseIterable, Hashable, Sendable {
    case succeeds
    case failsOnce
}

/// One operation-specific session-store script.
public struct HermeticFixtureSessionStoreScript: Codable, Equatable, Hashable, Sendable {
    public let operation: HermeticFixtureSessionStoreOperation
    public let outcome: HermeticFixtureSessionStoreOutcome

    public init(
        operation: HermeticFixtureSessionStoreOperation,
        outcome: HermeticFixtureSessionStoreOutcome
    ) {
        self.operation = operation
        self.outcome = outcome
    }

    fileprivate var stableIdentifier: String {
        "\(operation.rawValue).\(outcome.rawValue)"
    }
}

/// The only capabilities accepted by the generic Community mutation script.
public enum HermeticFixtureGenericMutationCapability:
    String, Codable, CaseIterable, Hashable, Sendable
{
    case communityReply
    case communityLike
    case communityBookmark
}

/// Generic local write behavior shared by reply, like, and bookmark fixtures.
public enum HermeticFixtureGenericMutationBehavior:
    String, Codable, CaseIterable, Hashable, Sendable
{
    /// Complete locally and record one accepted fixture mutation.
    case accepted
    /// Keep the first local request pending until an explicit fixture release.
    case holdFirstRequest
    /// Reject the first dispatch before acceptance, then permit the exact retry.
    case offlineOnce
    /// Return local HTTP 503 once before permitting the exact retry.
    case server503Once
    /// Return local HTTP 429 once and preserve its retry deadline.
    case rateLimitedOnce
    /// Lose the first result, then prove absence by a read without redispatching.
    case responseLostNotAcceptedOnce
}

/// A generic Community write script with an explicit capability and outcome.
public struct HermeticFixtureGenericMutationScript: Codable, Equatable, Hashable, Sendable {
    public let capability: HermeticFixtureGenericMutationCapability
    public let behavior: HermeticFixtureGenericMutationBehavior

    public init(
        capability: HermeticFixtureGenericMutationCapability,
        behavior: HermeticFixtureGenericMutationBehavior
    ) {
        self.capability = capability
        self.behavior = behavior
    }

    fileprivate var stableIdentifier: String {
        "\(capability.rawValue).\(behavior.rawValue)"
    }

    fileprivate var isValid: Bool {
        HermeticFixtureGenericMutationCapability.allCases.contains(capability) &&
            HermeticFixtureGenericMutationBehavior.allCases.contains(behavior)
    }
}

/// Authoritative blocked queue from the integrated Wave 84/84B platform handoffs.
public enum HermeticFixtureBlockedRequirementKey:
    String, Codable, CaseIterable, Hashable, Sendable
{
    case foundationCatalogRootAdoption
    case dashboardExtraStudyUnavailable
    case dashboardPriorityReviewProfiles
    case progressHeatMapProfile
    case progressCorrectPercentage
    case progressAccountOrigin
    case progressStudyStreakProfile
    case progressWidgetSaveFailure
    case reviewAcceptedFinalizationWriteFailure
    case reviewGenerationTransitionBinding
    case lessonConsumedPairRestoration
    case lessonPrimaryReadingVariants
    case lessonHighWorkloadPickerConfirmation
    case subjectDetailSubresourceEmpty
    case subjectRelationshipsOfficialDense
    case durableOnboarding
    case fixedFreshness
    case accountSwitchIsolation
    case completeAccountTransitionComposition
    case extraStudyStrictNoMatchingVoice
    case extraStudyFinalIntegratedIsolation
    case communitySignedOutPublicReads
    case communityPublicReadUnauthorized
    case communitySessionInvalidationProfiles
    case communityPurposeSpecificEmptyStates
    case communityLoadedMalformed
    case communityLoadedPermission
    case communityLoadedTimeout
    case communitySnapshotPaginationComposition
    case communityAccountTransitionCleanup
    case communityAuthorizationCoordinator
}

/// Persistence rules shared by all scripts in this catalog.
public struct HermeticFixtureScriptPersistenceContract: Equatable, Sendable {
    public enum Scope: String, Codable, Hashable, Sendable {
        case runAndAccount
    }

    public let scope: Scope
    public let preservesConsumedFailOnceAcrossRelaunch: Bool
    public let resetRequiresExplicitRunScopedAction: Bool

    public init(
        scope: Scope,
        preservesConsumedFailOnceAcrossRelaunch: Bool,
        resetRequiresExplicitRunScopedAction: Bool
    ) {
        self.scope = scope
        self.preservesConsumedFailOnceAcrossRelaunch = preservesConsumedFailOnceAcrossRelaunch
        self.resetRequiresExplicitRunScopedAction = resetRequiresExplicitRunScopedAction
    }
}

/// Typed Wave 84 handoff contract for root fixture composition.
///
/// This value catalog does not parse launch arguments or claim that root factories
/// expose these scripts. It gives root composition one closed, orthogonal contract
/// to implement without constructing production dependencies.
public struct HermeticFixtureScriptCatalog: Sendable {
    public let readScriptsBySurface:
        [HermeticFixtureReadSurface: Set<HermeticFixtureReadScript>]
    public let validationScriptsBySurface:
        [HermeticFixtureValidationSurface: Set<HermeticFixtureValidationScript>]
    public let notificationLifecycleScripts: Set<HermeticFixtureNotificationLifecycleScript>
    public let sessionStoreScripts: Set<HermeticFixtureSessionStoreScript>
    public let genericMutationScripts: Set<HermeticFixtureGenericMutationScript>
    public let reviewRecoveryScripts: Set<HermeticFixtureReviewRecoveryScript>
    public let reviewLifecycleScripts: Set<HermeticFixtureReviewLifecycleScript>
    public let lessonInitialSessionScripts: Set<HermeticFixtureLessonInitialSessionScript>
    public let lessonQueueReadScripts: Set<HermeticFixtureLessonQueueReadScript>
    public let persistence: HermeticFixtureScriptPersistenceContract
    public let blockedRequirements: Set<HermeticFixtureBlockedRequirementKey>

    /// The implemented platform foundation; outstanding handoffs remain explicit.
    public static let wave85Foundation: HermeticFixtureScriptCatalog = {
        let initialSuccess = makeRead(
            phase: .initial,
            gate: .immediate,
            outcome: .succeeds,
            dataPolicy: .noPriorData
        )
        let initialHeld = makeRead(
            phase: .initial,
            gate: .heldUntilReleased,
            outcome: .succeeds,
            dataPolicy: .noPriorData
        )
        let refreshHeld = makeRead(
            phase: .refresh,
            gate: .heldUntilReleased,
            outcome: .succeeds,
            dataPolicy: .retainLoadedData
        )
        let initialFailures = transientFailures.map { failure in
            makeRead(
                phase: .initial,
                gate: .immediate,
                outcome: .failsOnce(failure),
                dataPolicy: .noPriorData
            )
        }
        let retainedRefreshFailures = transientFailures.map { failure in
            makeRead(
                phase: .refresh,
                gate: .immediate,
                outcome: .failsOnce(failure),
                dataPolicy: .retainLoadedData
            )
        }
        let heldInitialFailures = transientFailures.map { failure in
            makeRead(
                phase: .initial,
                gate: .heldUntilReleased,
                outcome: .failsOnce(failure),
                dataPolicy: .noPriorData
            )
        }
        let heldRetainedRefreshFailures = transientFailures.map { failure in
            makeRead(
                phase: .refresh,
                gate: .heldUntilReleased,
                outcome: .failsOnce(failure),
                dataPolicy: .retainLoadedData
            )
        }
        let completeReadFamily = Set(
            [initialSuccess, initialHeld, refreshHeld] +
                initialFailures + retainedRefreshFailures +
                heldInitialFailures + heldRetainedRefreshFailures
        )

        let broadReadSurfaces: Set<HermeticFixtureReadSurface> = [
            .progress,
            .subjectCatalog,
            .subjectSearch,
            .settingsFreshness,
            .communityFeedRefresh,
            .communityCategoryRefresh,
            .communitySearch,
            .communityTopic,
            .communityTopicPagination,
            .communityPostPagination,
            .communityLoadedContent
        ]
        let isolatedSubresourceSurfaces: Set<HermeticFixtureReadSurface> = [
            .lessonStudyMaterial,
            .subjectDetailAdjacent,
            .subjectDetailStudyMaterial,
            .subjectDetailPatterns,
            .subjectDetailProgress,
            .subjectDetailStatistics
        ]

        var reads = Dictionary(
            uniqueKeysWithValues: broadReadSurfaces.map { ($0, completeReadFamily) }
        )
        for surface in isolatedSubresourceSurfaces {
            reads[surface] = Set(
                [initialSuccess, initialHeld] + initialFailures + heldInitialFailures
            )
        }
        reads[.dashboardPriority] = Set(
            [initialSuccess] + initialFailures + heldInitialFailures
        )

        let heldAccepted = makeValidation(
            gate: .heldUntilReleased,
            outcome: .resolves(.accepted)
        )
        let validationFailureScripts = transientFailures.map { failure in
            makeValidation(
                gate: .immediate,
                outcome: .failsOnce(failure, then: .accepted)
            )
        }
        let heldValidationFailureScripts = transientFailures.map { failure in
            makeValidation(
                gate: .heldUntilReleased,
                outcome: .failsOnce(failure, then: .accepted)
            )
        }
        let standardValidationScripts = Set(
            [
                makeValidation(gate: .immediate, outcome: .resolves(.accepted)),
                makeValidation(gate: .immediate, outcome: .resolves(.rejected)),
                heldAccepted
            ] + validationFailureScripts + heldValidationFailureScripts
        )
        let completionRecoveryScripts = transientFailures.flatMap { failure in
            [HermeticFixtureReadGate.immediate, .heldUntilReleased].flatMap { gate in
                [HermeticFixtureValidationResult.rejected, .unknown].map { result in
                    makeValidation(
                        gate: gate,
                        outcome: .failsOnce(failure, then: result)
                    )
                }
            }
        }
        let completionStatusScripts = standardValidationScripts
            .union([
                makeValidation(gate: .immediate, outcome: .resolves(.unknown)),
                makeValidation(gate: .heldUntilReleased, outcome: .resolves(.rejected))
            ])
            .union(completionRecoveryScripts)

        let sessionStoreScripts = Set(
            HermeticFixtureSessionStoreOperation.allCases.flatMap { operation in
                HermeticFixtureSessionStoreOutcome.allCases.map { outcome in
                    HermeticFixtureSessionStoreScript(operation: operation, outcome: outcome)
                }
            }
        )
        let genericMutationScripts = Set(
            HermeticFixtureGenericMutationCapability.allCases.flatMap { capability in
                HermeticFixtureGenericMutationBehavior.allCases.map { behavior in
                    HermeticFixtureGenericMutationScript(
                        capability: capability,
                        behavior: behavior
                    )
                }
            }
        )

        let catalog = HermeticFixtureScriptCatalog(
            readScriptsBySurface: reads,
            validationScriptsBySurface: [
                .authenticationToken: standardValidationScripts,
                .lessonMeaningSource: standardValidationScripts,
                .lessonCompletionStatus: completionStatusScripts
            ],
            notificationLifecycleScripts: Set(
                HermeticFixtureNotificationLifecycleScript.allCases
            ),
            sessionStoreScripts: sessionStoreScripts,
            genericMutationScripts: genericMutationScripts,
            reviewRecoveryScripts: Set(HermeticFixtureReviewRecoveryScript.allCases),
            reviewLifecycleScripts: Set(HermeticFixtureReviewLifecycleScript.allCases),
            lessonInitialSessionScripts: Set(
                HermeticFixtureLessonInitialSessionScript.allCases
            ),
            lessonQueueReadScripts: Set(HermeticFixtureLessonQueueReadScript.allCases),
            persistence: HermeticFixtureScriptPersistenceContract(
                scope: .runAndAccount,
                preservesConsumedFailOnceAcrossRelaunch: true,
                resetRequiresExplicitRunScopedAction: true
            ),
            blockedRequirements: [
                .foundationCatalogRootAdoption,
                .dashboardExtraStudyUnavailable,
                .dashboardPriorityReviewProfiles,
                .progressHeatMapProfile,
                .progressStudyStreakProfile,
                .lessonConsumedPairRestoration,
                .lessonPrimaryReadingVariants,
                .lessonHighWorkloadPickerConfirmation,
                .subjectDetailSubresourceEmpty,
                .subjectRelationshipsOfficialDense,
                .completeAccountTransitionComposition,
                .extraStudyStrictNoMatchingVoice,
                .extraStudyFinalIntegratedIsolation,
                .communitySessionInvalidationProfiles,
                .communityPurposeSpecificEmptyStates,
                .communityLoadedMalformed,
                .communityLoadedPermission,
                .communityLoadedTimeout,
                .communitySnapshotPaginationComposition,
                .communityAccountTransitionCleanup,
                .communityAuthorizationCoordinator
            ]
        )
        do {
            try catalog.validateUniqueIdentities()
        } catch {
            preconditionFailure("Invalid required fixture script catalog: \(error)")
        }
        return catalog
    }()

    public init(
        readScriptsBySurface: [HermeticFixtureReadSurface: Set<HermeticFixtureReadScript>],
        validationScriptsBySurface:
            [HermeticFixtureValidationSurface: Set<HermeticFixtureValidationScript>],
        notificationLifecycleScripts: Set<HermeticFixtureNotificationLifecycleScript>,
        sessionStoreScripts: Set<HermeticFixtureSessionStoreScript>,
        genericMutationScripts: Set<HermeticFixtureGenericMutationScript>,
        reviewRecoveryScripts: Set<HermeticFixtureReviewRecoveryScript>,
        reviewLifecycleScripts: Set<HermeticFixtureReviewLifecycleScript>,
        lessonInitialSessionScripts: Set<HermeticFixtureLessonInitialSessionScript>,
        lessonQueueReadScripts: Set<HermeticFixtureLessonQueueReadScript>,
        persistence: HermeticFixtureScriptPersistenceContract,
        blockedRequirements: Set<HermeticFixtureBlockedRequirementKey>
    ) {
        self.readScriptsBySurface = readScriptsBySurface
        self.validationScriptsBySurface = validationScriptsBySurface
        self.notificationLifecycleScripts = notificationLifecycleScripts
        self.sessionStoreScripts = sessionStoreScripts
        self.genericMutationScripts = genericMutationScripts
        self.reviewRecoveryScripts = reviewRecoveryScripts
        self.reviewLifecycleScripts = reviewLifecycleScripts
        self.lessonInitialSessionScripts = lessonInitialSessionScripts
        self.lessonQueueReadScripts = lessonQueueReadScripts
        self.persistence = persistence
        self.blockedRequirements = blockedRequirements
    }

    /// Rejects any catalog whose typed dimensions collapse to the same durable identity.
    public func validateUniqueIdentities() throws {
        let identities = allStateKeys.map(\.storageIdentifier) + reviewLifecycleScripts.map {
            "review-lifecycle.\($0.rawValue)"
        }
        guard Set(identities).count == identities.count else {
            let duplicate = Dictionary(grouping: identities, by: { $0 })
                .first(where: { $0.value.count > 1 })?.key ?? "unknown"
            throw HermeticFixtureScriptContractError.duplicateScriptIdentity(duplicate)
        }
    }

    /// Every typed script identity that may consume run-scoped state.
    public var allStateKeys: [HermeticFixtureScriptStateKey] {
        let reads: [HermeticFixtureScriptStateKey] = readScriptsBySurface.flatMap {
            surface, scripts in
            scripts.map {
                HermeticFixtureScriptStateKey.read(surface: surface, script: $0)
            }
        }
        let validations: [HermeticFixtureScriptStateKey] = validationScriptsBySurface.flatMap {
            surface, scripts in
            scripts.map {
                HermeticFixtureScriptStateKey.validation(surface: surface, script: $0)
            }
        }
        let notifications: [HermeticFixtureScriptStateKey] = notificationLifecycleScripts.map {
            HermeticFixtureScriptStateKey.notification($0)
        }
        let sessionStore: [HermeticFixtureScriptStateKey] = sessionStoreScripts.map {
            HermeticFixtureScriptStateKey.sessionStore($0)
        }
        let mutations: [HermeticFixtureScriptStateKey] = genericMutationScripts.map {
            HermeticFixtureScriptStateKey.genericMutation($0)
        }
        let reviewRecovery: [HermeticFixtureScriptStateKey] = reviewRecoveryScripts.map {
            HermeticFixtureScriptStateKey.reviewRecovery($0)
        }
        let lessonInitialSession: [HermeticFixtureScriptStateKey] =
            lessonInitialSessionScripts.map {
                HermeticFixtureScriptStateKey.lessonInitialSession($0)
            }
        let lessonQueueRead = lessonQueueReadScripts.map {
            HermeticFixtureScriptStateKey.lessonQueueRead($0)
        }
        return reads + validations + notifications + sessionStore + mutations + reviewRecovery +
            lessonInitialSession + lessonQueueRead
    }

    private static let transientFailures: [HermeticFixtureTransientFailure] = [
        .offline,
        .serverUnavailable(statusCode: 503),
        .rateLimited(retryAfterSeconds: 3)
    ]

    private static func makeRead(
        phase: HermeticFixtureReadPhase,
        gate: HermeticFixtureReadGate,
        outcome: HermeticFixtureReadOutcome,
        dataPolicy: HermeticFixtureReadDataPolicy
    ) -> HermeticFixtureReadScript {
        do {
            return try HermeticFixtureReadScript(
                phase: phase,
                gate: gate,
                outcome: outcome,
                dataPolicy: dataPolicy
            )
        } catch {
            preconditionFailure("Invalid required read script: \(error)")
        }
    }

    private static func makeValidation(
        gate: HermeticFixtureReadGate,
        outcome: HermeticFixtureValidationOutcome
    ) -> HermeticFixtureValidationScript {
        do {
            return try HermeticFixtureValidationScript(gate: gate, outcome: outcome)
        } catch {
            preconditionFailure("Invalid required validation script: \(error)")
        }
    }
}

/// A typed durable key; arbitrary strings cannot enter the script-state store.
public enum HermeticFixtureScriptStateKey: Codable, Equatable, Hashable, Sendable {
    case read(surface: HermeticFixtureReadSurface, script: HermeticFixtureReadScript)
    case validation(
        surface: HermeticFixtureValidationSurface,
        script: HermeticFixtureValidationScript
    )
    case notification(HermeticFixtureNotificationLifecycleScript)
    case sessionStore(HermeticFixtureSessionStoreScript)
    case genericMutation(HermeticFixtureGenericMutationScript)
    case reviewRecovery(HermeticFixtureReviewRecoveryScript)
    case lessonInitialSession(HermeticFixtureLessonInitialSessionScript)
    case lessonQueueRead(HermeticFixtureLessonQueueReadScript)

    public var storageIdentifier: String {
        switch self {
        case .read(let surface, let script):
            "read.\(surface.rawValue).\(script.stableIdentifier)"
        case .validation(let surface, let script):
            "validation.\(surface.rawValue).\(script.stableIdentifier)"
        case .notification(let script):
            "notification.\(script.rawValue)"
        case .sessionStore(let script):
            "session-store.\(script.stableIdentifier)"
        case .genericMutation(let script):
            "mutation.\(script.stableIdentifier)"
        case .reviewRecovery(let script):
            "review-recovery.\(script.rawValue)"
        case .lessonInitialSession(let script):
            "lesson-initial-session.\(script.rawValue)"
        case .lessonQueueRead(let script):
            "lesson-queue-read.\(script.rawValue)"
        }
    }

    fileprivate var isValid: Bool {
        switch self {
        case .read(_, let script):
            script.isValid
        case .validation(_, let script):
            script.isValid
        case .notification, .sessionStore:
            true
        case .genericMutation(let script):
            script.isValid
        case .reviewRecovery:
            true
        case .lessonInitialSession:
            true
        case .lessonQueueRead:
            true
        }
    }
}

/// A structurally fixture-only local storage capability.
///
/// The only public factory reads actual process state, requires the activated
/// one-way fixture boundary and a validated run ID, then constructs a suite
/// whose name starts with `WaniKani.Fixtures.`.
/// Raw `UserDefaults` values never enter the public storage API.
public struct HermeticFixtureScriptStorageCapability: @unchecked Sendable {
    let defaults: UserDefaults
    public let scope: FixtureAccountScope
    public let suiteName: String

    public static func fixtureProcess(
        accountID: String
    ) throws -> HermeticFixtureScriptStorageCapability {
        try issue(
            arguments: ProcessInfo.processInfo.arguments,
            environment: ProcessInfo.processInfo.environment,
            boundaryIsActive: ProductionDependencyConstructionAudit.isFixtureBoundaryActive,
            accountID: accountID
        )
    }

    /// Internal test seam for proving issuance rejects forged process inputs.
    static func testingFixtureProcess(
        arguments: [String],
        environment: [String: String],
        boundaryIsActive: Bool,
        accountID: String
    ) throws -> HermeticFixtureScriptStorageCapability {
        try issue(
            arguments: arguments,
            environment: environment,
            boundaryIsActive: boundaryIsActive,
            accountID: accountID
        )
    }

    private static func issue(
        arguments: [String],
        environment: [String: String],
        boundaryIsActive: Bool,
        accountID: String
    ) throws -> HermeticFixtureScriptStorageCapability {
        guard boundaryIsActive else {
            throw HermeticFixtureScriptContractError.fixtureBoundaryInactive
        }
        guard HermeticFixtureProcessBoundary.isFixtureMode(
            arguments: arguments,
            environment: environment
        ) else {
            throw HermeticFixtureScriptContractError.fixtureModeRequired
        }
        guard let runID = environment["WANIKANI_UI_TEST_RUN_ID"], !runID.isEmpty else {
            throw HermeticFixtureScriptContractError.missingFixtureRunID
        }
        let scope = try FixtureAccountScope(runID: runID, accountID: accountID)
        let suiteName = "WaniKani.Fixtures.ScriptState.\(scope.storagePartition)"
        guard suiteName.hasPrefix("WaniKani.Fixtures."),
              let defaults = UserDefaults(suiteName: suiteName) else {
            throw HermeticFixtureScriptContractError.fixtureStorageUnavailable
        }
        return HermeticFixtureScriptStorageCapability(
            defaults: defaults,
            scope: scope,
            suiteName: suiteName
        )
    }

    private init(defaults: UserDefaults, scope: FixtureAccountScope, suiteName: String) {
        self.defaults = defaults
        self.scope = scope
        self.suiteName = suiteName
    }
}

/// Storage keys for one run-and-account scoped fixture-script state envelope.
public struct HermeticFixtureScriptStateStorageKeys: Equatable, Sendable {
    public let active: String
    public let corruptionMarker: String
}

final class HermeticFixtureStorageCriticalSection: @unchecked Sendable {
    static let shared = HermeticFixtureStorageCriticalSection()
    private let lock = NSLock()

    func sync<Value>(_ operation: () throws -> Value) rethrows -> Value {
        lock.lock()
        defer { lock.unlock() }
        return try operation()
    }

    func sync<Value>(
        onContention: () -> Void,
        _ operation: () throws -> Value
    ) rethrows -> Value {
        if lock.try() {
            defer { lock.unlock() }
            return try operation()
        }

        onContention()
        lock.lock()
        defer { lock.unlock() }
        return try operation()
    }
}

enum HermeticFixtureBoundedPersistenceTransition: Equatable, Sendable {
    case failed(attemptCount: Int)
    case awaitingConfirmation(attemptCount: Int)
    case confirmationRequired(attemptCount: Int)
}

/// Local run-scoped attempt state for hold/fail-once scripts.
///
/// Callers must inject a fixture-only `UserDefaults` suite. The store has no
/// default initializer and cannot construct production persistence, Keychain,
/// authentication, repositories, singletons, or transport.
public actor UserDefaultsHermeticFixtureScriptStateStore {
    private struct Entry: Codable, Equatable {
        let key: HermeticFixtureScriptStateKey
        var attemptCount: Int
        var lessonSessionBinding: HermeticFixtureLessonSessionBinding?

        init(
            key: HermeticFixtureScriptStateKey,
            attemptCount: Int,
            lessonSessionBinding: HermeticFixtureLessonSessionBinding? = nil
        ) {
            self.key = key
            self.attemptCount = attemptCount
            self.lessonSessionBinding = lessonSessionBinding
        }
    }

    private struct Envelope: Codable, Equatable {
        let version: Int
        let scope: FixtureAccountScope
        var entries: [Entry]
    }

    private static let version = 2
    private static let storageCoordination = HermeticFixtureStorageCriticalSection.shared

    private let defaults: UserDefaults
    private let scope: FixtureAccountScope
    public nonisolated let storageKeys: HermeticFixtureScriptStateStorageKeys

    public init(capability: HermeticFixtureScriptStorageCapability) {
        self.defaults = capability.defaults
        self.scope = capability.scope
        let active = "WaniKani.Fixtures.ScriptState.v2.\(capability.scope.storagePartition)"
        self.storageKeys = HermeticFixtureScriptStateStorageKeys(
            active: active,
            corruptionMarker: "\(active).corrupt"
        )
    }

    /// Test-only injection seam; root production targets cannot access this initializer.
    init(
        testingDefaults defaults: UserDefaults,
        scope: FixtureAccountScope,
        namespace: String = "WaniKani.Fixtures.ScriptState.Tests.v2"
    ) {
        self.defaults = defaults
        self.scope = scope
        let active = "\(namespace).\(scope.storagePartition)"
        self.storageKeys = HermeticFixtureScriptStateStorageKeys(
            active: active,
            corruptionMarker: "\(active).corrupt"
        )
    }

    /// Records and durably returns the next one-based attempt number.
    @discardableResult
    public func recordAttempt(for key: HermeticFixtureScriptStateKey) throws -> Int {
        try recordAttempt(for: key, rejectingCancellation: false)
    }

    /// Records an attempt only while the calling task remains active.
    public func recordAttemptUnlessCancelled(
        for key: HermeticFixtureScriptStateKey
    ) throws -> Int {
        try recordAttempt(for: key, rejectingCancellation: true)
    }

    private func recordAttempt(
        for key: HermeticFixtureScriptStateKey,
        rejectingCancellation: Bool
    ) throws -> Int {
        if rejectingCancellation {
            try Task.checkCancellation()
        }
        return try Self.storageCoordination.sync {
            if rejectingCancellation {
                try Task.checkCancellation()
            }
            var envelope = try loadEnvelope()
            if let index = envelope.entries.firstIndex(where: { $0.key == key }) {
                guard envelope.entries[index].attemptCount < Int.max else {
                    markCorrupt()
                    throw HermeticFixtureScriptContractError.corruptRunState
                }
                envelope.entries[index].attemptCount += 1
                if rejectingCancellation {
                    try Task.checkCancellation()
                }
                try persist(envelope)
                return envelope.entries[index].attemptCount
            }
            envelope.entries.append(Entry(key: key, attemptCount: 1))
            if rejectingCancellation {
                try Task.checkCancellation()
            }
            try persist(envelope)
            return 1
        }
    }

    /// Returns the durable attempt count without consuming another outcome.
    public func attemptCount(for key: HermeticFixtureScriptStateKey) throws -> Int {
        try Self.storageCoordination.sync {
            let envelope = try loadEnvelope()
            return envelope.entries.first(where: { $0.key == key })?.attemptCount ?? 0
        }
    }

    /// Atomically consumes a one-shot script once across concurrent executors.
    public func consumeOnce(for key: HermeticFixtureScriptStateKey) throws -> Bool {
        try Task.checkCancellation()
        return try Self.storageCoordination.sync {
            try Task.checkCancellation()
            var envelope = try loadEnvelope()
            guard !envelope.entries.contains(where: { $0.key == key }) else {
                return false
            }
            envelope.entries.append(Entry(key: key, attemptCount: 1))
            try Task.checkCancellation()
            try persist(envelope)
            return true
        }
    }

    /// Atomically consumes one local failure, then binds an exact snapshot for
    /// post-insert confirmation without claiming that the session is durable.
    func failOnceThenPreparePersistence(
        for key: HermeticFixtureScriptStateKey,
        binding: HermeticFixtureLessonSessionBinding
    ) throws -> HermeticFixtureBoundedPersistenceTransition {
        try Task.checkCancellation()
        return try Self.storageCoordination.sync {
            try Task.checkCancellation()
            var envelope = try loadEnvelope()
            if let index = envelope.entries.firstIndex(where: { $0.key == key }) {
                switch envelope.entries[index].attemptCount {
                case 1:
                    envelope.entries[index].attemptCount = 2
                    envelope.entries[index].lessonSessionBinding = binding
                    try Task.checkCancellation()
                    try persist(envelope)
                    return .awaitingConfirmation(attemptCount: 2)
                case 2:
                    guard envelope.entries[index].lessonSessionBinding == binding else {
                        throw HermeticFixtureScriptContractError
                            .lessonInitialSessionSnapshotMismatch
                    }
                    return .awaitingConfirmation(attemptCount: 2)
                case 3:
                    guard envelope.entries[index].lessonSessionBinding == binding else {
                        throw HermeticFixtureScriptContractError
                            .lessonInitialSessionSnapshotMismatch
                    }
                    return .confirmationRequired(attemptCount: 3)
                default:
                    markCorrupt()
                    throw HermeticFixtureScriptContractError.corruptRunState
                }
            }
            envelope.entries.append(Entry(key: key, attemptCount: 1))
            try Task.checkCancellation()
            try persist(envelope)
            return .failed(attemptCount: 1)
        }
    }

    /// Binds the successful control for post-insert confirmation without
    /// representing a counter write as Lesson-session durability.
    func preparePersistenceOnce(
        for key: HermeticFixtureScriptStateKey,
        binding: HermeticFixtureLessonSessionBinding
    ) throws -> HermeticFixtureBoundedPersistenceTransition {
        try Task.checkCancellation()
        return try Self.storageCoordination.sync {
            try Task.checkCancellation()
            var envelope = try loadEnvelope()
            if let entry = envelope.entries.first(where: { $0.key == key }) {
                guard entry.lessonSessionBinding == binding else {
                    throw HermeticFixtureScriptContractError
                        .lessonInitialSessionSnapshotMismatch
                }
                switch entry.attemptCount {
                case 1:
                    return .awaitingConfirmation(attemptCount: 1)
                case 2:
                    return .confirmationRequired(attemptCount: 2)
                default:
                    markCorrupt()
                    throw HermeticFixtureScriptContractError.corruptRunState
                }
            }
            envelope.entries.append(Entry(
                key: key,
                attemptCount: 1,
                lessonSessionBinding: binding
            ))
            try Task.checkCancellation()
            try persist(envelope)
            return .awaitingConfirmation(attemptCount: 1)
        }
    }

    /// Marks a prepared snapshot durable only after the adapter reloads and
    /// presents byte-equivalent fixture-owned session evidence.
    func acknowledgePreparedPersistence(
        for key: HermeticFixtureScriptStateKey,
        proof: HermeticFixtureLessonSessionDurableProof,
        lessonSessionStorageKey: String,
        pendingAttemptCount: Int,
        confirmedAttemptCount: Int,
        afterLiveValidation: (() -> Void)? = nil
    ) throws -> Bool {
        try Task.checkCancellation()
        return try Self.storageCoordination.sync {
            try Task.checkCancellation()
            guard proof.scope == scope else {
                throw HermeticFixtureScriptContractError.fixtureScopeMismatch
            }
            guard let sessionData = defaults.data(forKey: lessonSessionStorageKey),
                  let sessionEnvelope = try? JSONDecoder().decode(
                    HermeticFixtureLessonSessionEnvelope.self,
                    from: sessionData
                  ),
                  sessionEnvelope.version == HermeticFixtureLessonSessionStore.envelopeVersion,
                  sessionEnvelope.scope == proof.scope else {
                throw HermeticFixtureScriptContractError.lessonFixtureSessionStoreMissing
            }
            guard sessionEnvelope.binding == proof.binding else {
                throw HermeticFixtureScriptContractError
                    .lessonFixtureSessionStoreSnapshotMismatch
            }
            _ = try HermeticFixtureLessonSessionCanonicalizer.decodeSession(
                from: sessionEnvelope.binding
            )
            afterLiveValidation?()
            try Task.checkCancellation()
            var envelope = try loadEnvelope()
            guard let index = envelope.entries.firstIndex(where: { $0.key == key }) else {
                throw HermeticFixtureScriptContractError
                    .lessonInitialSessionConfirmationNotPrepared
            }
            guard envelope.entries[index].lessonSessionBinding == proof.binding else {
                throw HermeticFixtureScriptContractError.lessonInitialSessionSnapshotMismatch
            }
            switch envelope.entries[index].attemptCount {
            case pendingAttemptCount:
                envelope.entries[index].attemptCount = confirmedAttemptCount
                try Task.checkCancellation()
                try persist(envelope)
                return true
            case confirmedAttemptCount:
                return false
            default:
                markCorrupt()
                throw HermeticFixtureScriptContractError.corruptRunState
            }
        }
    }

    /// Clears only this run-and-account partition after an explicit fixture reset.
    public func resetRunScopedState() {
        Self.storageCoordination.sync {
            defaults.removeObject(forKey: storageKeys.active)
            defaults.removeObject(forKey: storageKeys.corruptionMarker)
        }
    }

    private func loadEnvelope() throws -> Envelope {
        guard defaults.object(forKey: storageKeys.corruptionMarker) == nil else {
            throw HermeticFixtureScriptContractError.corruptRunState
        }
        guard let stored = defaults.object(forKey: storageKeys.active) else {
            return Envelope(version: Self.version, scope: scope, entries: [])
        }
        guard let data = stored as? Data,
              let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
              envelope.version == Self.version,
              envelope.scope == scope,
              envelope.entries.allSatisfy({ (1..<Int.max).contains($0.attemptCount) }),
              envelope.entries.allSatisfy({ $0.key.isValid }),
              Set(envelope.entries.map(\.key)).count == envelope.entries.count else {
            markCorrupt()
            throw HermeticFixtureScriptContractError.corruptRunState
        }
        return envelope
    }

    private func persist(_ envelope: Envelope) throws {
        guard envelope.entries.allSatisfy({ (1..<Int.max).contains($0.attemptCount) }),
              let data = try? JSONEncoder().encode(envelope),
              (try? JSONDecoder().decode(Envelope.self, from: data)) == envelope else {
            markCorrupt()
            throw HermeticFixtureScriptContractError.corruptRunState
        }
        defaults.set(data, forKey: storageKeys.active)
    }

    private func markCorrupt() {
        defaults.set(true, forKey: storageKeys.corruptionMarker)
        defaults.removeObject(forKey: storageKeys.active)
    }
}
