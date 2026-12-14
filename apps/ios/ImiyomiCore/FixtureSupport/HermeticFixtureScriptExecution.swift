import Foundation

/// A closed-world selection from the hermetic script catalog.
public enum HermeticFixtureScriptSelector: Equatable, Hashable, Sendable {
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

    public var stateKey: HermeticFixtureScriptStateKey {
        switch self {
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

/// Metadata resolved before a script is allowed to consume durable state.
public struct HermeticFixtureResolvedReadScript: Equatable, Sendable {
    public let surface: HermeticFixtureReadSurface
    public let script: HermeticFixtureReadScript
    public let stateKey: HermeticFixtureScriptStateKey
    public let dataPolicy: HermeticFixtureReadDataPolicy
}

/// Metadata resolved before a validation script is allowed to consume durable state.
public struct HermeticFixtureResolvedValidationScript: Equatable, Sendable {
    public let surface: HermeticFixtureValidationSurface
    public let script: HermeticFixtureValidationScript
    public let stateKey: HermeticFixtureScriptStateKey
}

/// A catalog-approved script. Unsupported surface/script pairs never resolve.
public enum HermeticFixtureResolvedScript: Equatable, Sendable {
    case read(HermeticFixtureResolvedReadScript)
    case validation(HermeticFixtureResolvedValidationScript)
    case notification(
        script: HermeticFixtureNotificationLifecycleScript,
        stateKey: HermeticFixtureScriptStateKey
    )
    case sessionStore(
        script: HermeticFixtureSessionStoreScript,
        stateKey: HermeticFixtureScriptStateKey
    )
    case genericMutation(
        script: HermeticFixtureGenericMutationScript,
        stateKey: HermeticFixtureScriptStateKey
    )
    case reviewRecovery(
        script: HermeticFixtureReviewRecoveryScript,
        stateKey: HermeticFixtureScriptStateKey
    )
    case lessonInitialSession(
        script: HermeticFixtureLessonInitialSessionScript,
        stateKey: HermeticFixtureScriptStateKey
    )
    case lessonQueueRead(
        script: HermeticFixtureLessonQueueReadScript,
        stateKey: HermeticFixtureScriptStateKey
    )

    public var stateKey: HermeticFixtureScriptStateKey {
        switch self {
        case .read(let resolved):
            resolved.stateKey
        case .validation(let resolved):
            resolved.stateKey
        case .notification(_, let stateKey),
             .sessionStore(_, let stateKey),
             .genericMutation(_, let stateKey),
             .reviewRecovery(_, let stateKey),
             .lessonInitialSession(_, let stateKey),
             .lessonQueueRead(_, let stateKey):
            stateKey
        }
    }

    public var gate: HermeticFixtureReadGate {
        switch self {
        case .read(let resolved):
            resolved.script.gate
        case .validation(let resolved):
            resolved.script.gate
        case .genericMutation(let script, _):
            script.behavior == .holdFirstRequest ? .heldUntilReleased : .immediate
        case .lessonQueueRead(let script, _):
            script.gate
        case .notification, .sessionStore, .reviewRecovery, .lessonInitialSession:
            .immediate
        }
    }
}

/// Whether an explicit release woke a waiter or armed one future execution.
public enum HermeticFixtureReleaseResult: Equatable, Sendable {
    case resumedWaitingExecution
    case armedNextExecution
}

/// The local terminal emitted by a read attempt.
public enum HermeticFixtureReadTerminal: Equatable, Sendable {
    case succeeded
    case failed(HermeticFixtureTransientFailure)
}

/// A read result with the exact stale/empty-data policy retained as metadata.
public struct HermeticFixtureReadExecutionResult: Equatable, Sendable {
    public let attempt: Int
    public let terminal: HermeticFixtureReadTerminal
    public let dataPolicy: HermeticFixtureReadDataPolicy
}

/// The local terminal emitted by a validation attempt.
public enum HermeticFixtureValidationTerminal: Equatable, Sendable {
    case resolved(HermeticFixtureValidationResult)
    case failed(HermeticFixtureTransientFailure)
}

/// A validation attempt whose eventual accepted/rejected/unknown result is never inferred.
public struct HermeticFixtureValidationExecutionResult: Equatable, Sendable {
    public let attempt: Int
    public let terminal: HermeticFixtureValidationTerminal
}

/// Local notification authorization state used only by the fixture platform.
public enum HermeticFixtureNotificationExecutionTerminal: Equatable, Sendable {
    case notRequested
    case requestFailedLocally
    case authorized
    case revoked
}

/// One notification lifecycle attempt.
public struct HermeticFixtureNotificationExecutionResult: Equatable, Sendable {
    public let attempt: Int
    public let terminal: HermeticFixtureNotificationExecutionTerminal
}

/// Local session-store result; it carries no credential or payload.
public enum HermeticFixtureSessionStoreExecutionTerminal: Equatable, Sendable {
    case succeeded
    case failedLocally
}

/// One operation-specific Community session-store attempt.
public struct HermeticFixtureSessionStoreExecutionResult: Equatable, Sendable {
    public let attempt: Int
    public let terminal: HermeticFixtureSessionStoreExecutionTerminal
}

/// Local Community mutation result. No case can dispatch external transport.
public enum HermeticFixtureGenericMutationExecutionTerminal: Equatable, Sendable {
    case accepted
    case offline
    case serverUnavailable(statusCode: Int)
    case rateLimited(retryAfterSeconds: Int)
    case responseLost
}

/// One capability-specific Community mutation attempt.
public struct HermeticFixtureGenericMutationExecutionResult: Equatable, Sendable {
    public let attempt: Int
    public let capability: HermeticFixtureGenericMutationCapability
    public let terminal: HermeticFixtureGenericMutationExecutionTerminal
}

/// The read-only operation allowed after a locally lost mutation response.
public enum HermeticFixtureGenericMutationVerificationOperation: Equatable, Sendable {
    case verifyNotAccepted
}

/// The authoritative local result of mutation verification without redispatch.
public enum HermeticFixtureGenericMutationVerificationTerminal: Equatable, Sendable {
    case notAccepted
}

/// Read-only mutation verification tied to the original capability and dispatch attempt.
public struct HermeticFixtureGenericMutationVerificationResult: Equatable, Sendable {
    public let capability: HermeticFixtureGenericMutationCapability
    public let operation: HermeticFixtureGenericMutationVerificationOperation
    public let dispatchAttempt: Int
    public let terminal: HermeticFixtureGenericMutationVerificationTerminal
}

/// Executes only scripts declared by `wave85Foundation` and only with a fixture-issued store.
///
/// This actor owns no authentication, Keychain, production persistence, repository,
/// singleton, URL session, or transport. Held work can advance only through `release`.
public actor HermeticFixtureScriptExecutor {
    private struct ReleaseLease {
        let key: HermeticFixtureScriptStateKey
        let consumedPermit: Bool
        let ownsFirstRequestReservation: Bool
    }

    private struct ReleaseWaiter {
        let id: UUID
        let continuation: CheckedContinuation<Bool, any Error>
    }

    private let catalog: HermeticFixtureScriptCatalog
    private let stateStore: UserDefaultsHermeticFixtureScriptStateStore
    private let lessonSessionStore: HermeticFixtureLessonSessionStore
    private let reviewLifecycleStateStore: HermeticFixtureReviewLifecycleStateStore
    private let reviewLifecycleMutationRecorder:
        HermeticFixtureReviewLifecycleMutationRecorder
    private let scope: FixtureAccountScope
    private var armedReleaseKeys: Set<HermeticFixtureScriptStateKey> = []
    private var releaseWaiters: [HermeticFixtureScriptStateKey: [ReleaseWaiter]] = [:]
    private var firstRequestHoldReservations: Set<HermeticFixtureScriptStateKey> = []
    private var responseLostDispatchReservations: Set<HermeticFixtureScriptStateKey> = []

    /// Builds the reviewed foundation executor from a fixture-process capability.
    public static func wave85Foundation(
        capability: HermeticFixtureScriptStorageCapability,
        reviewLifecycleMutationRecorder: HermeticFixtureReviewLifecycleMutationRecorder = .init()
    ) -> HermeticFixtureScriptExecutor {
        HermeticFixtureScriptExecutor(
            catalog: .wave85Foundation,
            stateStore: UserDefaultsHermeticFixtureScriptStateStore(capability: capability),
            lessonSessionStore: HermeticFixtureLessonSessionStore(capability: capability),
            reviewLifecycleStateStore: HermeticFixtureReviewLifecycleStateStore(
                capability: capability
            ),
            reviewLifecycleMutationRecorder: reviewLifecycleMutationRecorder,
            scope: capability.scope
        )
    }

    private init(
        catalog: HermeticFixtureScriptCatalog,
        stateStore: UserDefaultsHermeticFixtureScriptStateStore,
        lessonSessionStore: HermeticFixtureLessonSessionStore,
        reviewLifecycleStateStore: HermeticFixtureReviewLifecycleStateStore,
        reviewLifecycleMutationRecorder: HermeticFixtureReviewLifecycleMutationRecorder,
        scope: FixtureAccountScope
    ) {
        self.catalog = catalog
        self.stateStore = stateStore
        self.lessonSessionStore = lessonSessionStore
        self.reviewLifecycleStateStore = reviewLifecycleStateStore
        self.reviewLifecycleMutationRecorder = reviewLifecycleMutationRecorder
        self.scope = scope
    }

    /// Resolves a typed selector only when its exact surface/capability pair is catalogued.
    public func resolve(
        _ selector: HermeticFixtureScriptSelector
    ) throws -> HermeticFixtureResolvedScript {
        switch selector {
        case .read(let surface, let script):
            guard catalog.readScriptsBySurface[surface]?.contains(script) == true else {
                throw HermeticFixtureScriptContractError.unsupportedSelector(
                    selector.stateKey.storageIdentifier
                )
            }
            return .read(HermeticFixtureResolvedReadScript(
                surface: surface,
                script: script,
                stateKey: selector.stateKey,
                dataPolicy: script.dataPolicy
            ))
        case .validation(let surface, let script):
            guard catalog.validationScriptsBySurface[surface]?.contains(script) == true else {
                throw HermeticFixtureScriptContractError.unsupportedSelector(
                    selector.stateKey.storageIdentifier
                )
            }
            return .validation(HermeticFixtureResolvedValidationScript(
                surface: surface,
                script: script,
                stateKey: selector.stateKey
            ))
        case .notification(let script):
            guard catalog.notificationLifecycleScripts.contains(script) else {
                throw HermeticFixtureScriptContractError.unsupportedSelector(
                    selector.stateKey.storageIdentifier
                )
            }
            return .notification(script: script, stateKey: selector.stateKey)
        case .sessionStore(let script):
            guard catalog.sessionStoreScripts.contains(script) else {
                throw HermeticFixtureScriptContractError.unsupportedSelector(
                    selector.stateKey.storageIdentifier
                )
            }
            return .sessionStore(script: script, stateKey: selector.stateKey)
        case .genericMutation(let script):
            guard catalog.genericMutationScripts.contains(script) else {
                throw HermeticFixtureScriptContractError.unsupportedSelector(
                    selector.stateKey.storageIdentifier
                )
            }
            return .genericMutation(script: script, stateKey: selector.stateKey)
        case .reviewRecovery(let script):
            guard catalog.reviewRecoveryScripts.contains(script) else {
                throw HermeticFixtureScriptContractError.unsupportedSelector(
                    selector.stateKey.storageIdentifier
                )
            }
            return .reviewRecovery(script: script, stateKey: selector.stateKey)
        case .lessonInitialSession(let script):
            guard catalog.lessonInitialSessionScripts.contains(script) else {
                throw HermeticFixtureScriptContractError.unsupportedSelector(
                    selector.stateKey.storageIdentifier
                )
            }
            return .lessonInitialSession(script: script, stateKey: selector.stateKey)
        case .lessonQueueRead(let script):
            guard catalog.lessonQueueReadScripts.contains(script) else {
                throw HermeticFixtureScriptContractError.unsupportedSelector(
                    selector.stateKey.storageIdentifier
                )
            }
            return .lessonQueueRead(script: script, stateKey: selector.stateKey)
        }
    }

    /// Releases exactly one held execution; immediate scripts fail closed.
    @discardableResult
    public func release(
        _ selector: HermeticFixtureScriptSelector
    ) async throws -> HermeticFixtureReleaseResult {
        let resolved = try resolve(selector)
        guard try await canRelease(resolved) else {
            throw HermeticFixtureScriptContractError.releaseRequiresHeldSelector(
                resolved.stateKey.storageIdentifier
            )
        }

        let key = resolved.stateKey
        if var waiters = releaseWaiters[key], !waiters.isEmpty {
            let waiter = waiters.removeFirst()
            if waiters.isEmpty {
                releaseWaiters.removeValue(forKey: key)
            } else {
                releaseWaiters[key] = waiters
            }
            waiter.continuation.resume(returning: true)
            return .resumedWaitingExecution
        }

        guard armedReleaseKeys.insert(key).inserted else {
            throw HermeticFixtureScriptContractError.releaseAlreadyArmed(
                key.storageIdentifier
            )
        }
        return .armedNextExecution
    }

    /// Number of currently suspended executions for deterministic test-harness coordination.
    public func waitingExecutionCount(
        for selector: HermeticFixtureScriptSelector
    ) throws -> Int {
        let resolved = try resolve(selector)
        return releaseWaiters[resolved.stateKey]?.count ?? 0
    }

    /// Durable attempt count without consuming the next fail-once result.
    public func consumedAttemptCount(
        for selector: HermeticFixtureScriptSelector
    ) async throws -> Int {
        let resolved = try resolve(selector)
        return try await stateStore.attemptCount(for: resolved.stateKey)
    }

    /// Executes one catalogued read after any explicit hold is released.
    public func executeRead(
        surface: HermeticFixtureReadSurface,
        script: HermeticFixtureReadScript
    ) async throws -> HermeticFixtureReadExecutionResult {
        let selector = HermeticFixtureScriptSelector.read(surface: surface, script: script)
        let resolved = try resolve(selector)
        let lease = try await acquireReleaseIfNeeded(resolved)
        let attempt: Int
        do {
            attempt = try await stateStore.recordAttemptUnlessCancelled(for: resolved.stateKey)
            finish(lease)
        } catch {
            rollback(lease)
            throw error
        }
        let terminal: HermeticFixtureReadTerminal
        switch script.outcome {
        case .succeeds:
            terminal = .succeeded
        case .failsOnce(let failure):
            terminal = attempt == 1 ? .failed(failure) : .succeeded
        }
        return HermeticFixtureReadExecutionResult(
            attempt: attempt,
            terminal: terminal,
            dataPolicy: script.dataPolicy
        )
    }

    /// Executes one closed Lesson queue read without production repository or transport access.
    public func executeLessonQueueRead(
        _ script: HermeticFixtureLessonQueueReadScript
    ) async throws -> HermeticFixtureLessonQueueReadExecutionResult {
        let resolved = try resolve(.lessonQueueRead(script))
        let lease = try await acquireReleaseIfNeeded(resolved)
        let attempt: Int
        do {
            attempt = try await stateStore.recordAttemptUnlessCancelled(for: resolved.stateKey)
            finish(lease)
        } catch {
            rollback(lease)
            throw error
        }
        let terminal: HermeticFixtureLessonQueueReadTerminal
        if attempt <= script.failureCount, let failure = script.failureTerminal {
            terminal = failure
        } else {
            terminal = .succeeded
        }
        return HermeticFixtureLessonQueueReadExecutionResult(
            attempt: attempt,
            terminal: terminal
        )
    }

    /// Executes one validation and preserves its exact terminal result after recovery.
    public func executeValidation(
        surface: HermeticFixtureValidationSurface,
        script: HermeticFixtureValidationScript
    ) async throws -> HermeticFixtureValidationExecutionResult {
        let selector = HermeticFixtureScriptSelector.validation(surface: surface, script: script)
        let resolved = try resolve(selector)
        let lease = try await acquireReleaseIfNeeded(resolved)
        let attempt: Int
        do {
            attempt = try await stateStore.recordAttemptUnlessCancelled(for: resolved.stateKey)
            finish(lease)
        } catch {
            rollback(lease)
            throw error
        }
        let terminal: HermeticFixtureValidationTerminal
        switch script.outcome {
        case .resolves(let result):
            terminal = .resolved(result)
        case .failsOnce(let failure, let result):
            terminal = attempt == 1 ? .failed(failure) : .resolved(result)
        }
        return HermeticFixtureValidationExecutionResult(
            attempt: attempt,
            terminal: terminal
        )
    }

    /// Executes one local notification-lifecycle step.
    public func executeNotification(
        _ script: HermeticFixtureNotificationLifecycleScript
    ) async throws -> HermeticFixtureNotificationExecutionResult {
        let selector = HermeticFixtureScriptSelector.notification(script)
        let resolved = try resolve(selector)
        let attempt = try await stateStore.recordAttemptUnlessCancelled(for: resolved.stateKey)
        let terminal: HermeticFixtureNotificationExecutionTerminal
        switch script {
        case .notRequested:
            terminal = .notRequested
        case .requestFailsOnceThenAuthorized:
            terminal = attempt == 1 ? .requestFailedLocally : .authorized
        case .authorizedThenRevoked:
            terminal = attempt == 1 ? .authorized : .revoked
        case .revokedThenRecovered:
            terminal = attempt == 1 ? .revoked : .authorized
        }
        return HermeticFixtureNotificationExecutionResult(
            attempt: attempt,
            terminal: terminal
        )
    }

    /// Executes one payload-free local session-store operation.
    public func executeSessionStore(
        _ script: HermeticFixtureSessionStoreScript
    ) async throws -> HermeticFixtureSessionStoreExecutionResult {
        let selector = HermeticFixtureScriptSelector.sessionStore(script)
        let resolved = try resolve(selector)
        let attempt = try await stateStore.recordAttemptUnlessCancelled(for: resolved.stateKey)
        let terminal: HermeticFixtureSessionStoreExecutionTerminal
        switch script.outcome {
        case .succeeds:
            terminal = .succeeded
        case .failsOnce:
            terminal = attempt == 1 ? .failedLocally : .succeeded
        }
        return HermeticFixtureSessionStoreExecutionResult(
            attempt: attempt,
            terminal: terminal
        )
    }

    /// Executes one capability-specific Community mutation without transport.
    public func executeGenericMutation(
        _ script: HermeticFixtureGenericMutationScript
    ) async throws -> HermeticFixtureGenericMutationExecutionResult {
        let selector = HermeticFixtureScriptSelector.genericMutation(script)
        let resolved = try resolve(selector)
        let isResponseLost = script.behavior == .responseLostNotAcceptedOnce
        if isResponseLost {
            let priorAttempts = try await stateStore.attemptCount(for: resolved.stateKey)
            guard priorAttempts == 0,
                  responseLostDispatchReservations.insert(resolved.stateKey).inserted else {
                throw HermeticFixtureScriptContractError.repeatedResponseLostDispatchForbidden(
                    resolved.stateKey.storageIdentifier
                )
            }
        }
        let lease: ReleaseLease?
        do {
            lease = try await acquireReleaseIfNeeded(resolved)
        } catch {
            responseLostDispatchReservations.remove(resolved.stateKey)
            throw error
        }
        let attempt: Int
        do {
            attempt = try await stateStore.recordAttemptUnlessCancelled(for: resolved.stateKey)
            finish(lease)
            responseLostDispatchReservations.remove(resolved.stateKey)
        } catch {
            rollback(lease)
            responseLostDispatchReservations.remove(resolved.stateKey)
            throw error
        }
        let terminal: HermeticFixtureGenericMutationExecutionTerminal
        switch script.behavior {
        case .accepted, .holdFirstRequest:
            terminal = .accepted
        case .offlineOnce:
            terminal = attempt == 1 ? .offline : .accepted
        case .server503Once:
            terminal = attempt == 1 ? .serverUnavailable(statusCode: 503) : .accepted
        case .rateLimitedOnce:
            terminal = attempt == 1 ? .rateLimited(retryAfterSeconds: 3) : .accepted
        case .responseLostNotAcceptedOnce:
            terminal = .responseLost
        }
        return HermeticFixtureGenericMutationExecutionResult(
            attempt: attempt,
            capability: script.capability,
            terminal: terminal
        )
    }

    /// Verifies a lost response as not accepted without recording another dispatch.
    public func verifyGenericMutationNotAccepted(
        _ script: HermeticFixtureGenericMutationScript
    ) async throws -> HermeticFixtureGenericMutationVerificationResult {
        let selector = HermeticFixtureScriptSelector.genericMutation(script)
        let resolved = try resolve(selector)
        guard script.behavior == .responseLostNotAcceptedOnce,
              try await stateStore.attemptCount(for: resolved.stateKey) == 1 else {
            throw HermeticFixtureScriptContractError.responseLostVerificationRequiresDispatch(
                resolved.stateKey.storageIdentifier
            )
        }
        return HermeticFixtureGenericMutationVerificationResult(
            capability: script.capability,
            operation: .verifyNotAccepted,
            dispatchAttempt: 1,
            terminal: .notAccepted
        )
    }

    /// Consumes one deterministic Review-recovery seed for this run and account.
    ///
    /// Reconstruction with the same capability recovers the same immutable seed but
    /// cannot claim a second fresh consumption. A different run or account receives
    /// its own first consumption.
    public func executeReviewRecovery(
        _ script: HermeticFixtureReviewRecoveryScript
    ) async throws -> HermeticFixtureReviewRecoveryExecutionResult {
        let selector = HermeticFixtureScriptSelector.reviewRecovery(script)
        let resolved = try resolve(selector)
        let didConsume = try await stateStore.consumeOnce(for: resolved.stateKey)
        let state = script.makeDeterministicState()
        return HermeticFixtureReviewRecoveryExecutionResult(
            script: script,
            state: state,
            actionGate: HermeticFixtureReviewRecoveryValidator.actionGate(for: state),
            newlyConsumed: didConsume,
            consumption: HermeticFixtureReviewRecoveryConsumptionState(
                consumed: 1,
                remaining: 0
            )
        )
    }

    /// Reports the persisted one-shot state without consuming the script.
    public func reviewRecoveryConsumptionState(
        for script: HermeticFixtureReviewRecoveryScript
    ) async throws -> HermeticFixtureReviewRecoveryConsumptionState {
        let resolved = try resolve(.reviewRecovery(script))
        let consumed = min(1, try await stateStore.attemptCount(for: resolved.stateKey))
        return HermeticFixtureReviewRecoveryConsumptionState(
            consumed: consumed,
            remaining: 1 - consumed
        )
    }

    /// Fails only the first accepted local-finalization write for this run and account.
    ///
    /// Request validation happens before durable state changes. The executor records only a
    /// local persistence result; it has no Review submission or reconciliation operation.
    public func executeReviewAcceptedFinalization(
        _ script: HermeticFixtureReviewLifecycleScript,
        request: HermeticFixtureReviewAcceptedFinalizationRequest
    ) async throws -> HermeticFixtureReviewLifecycleExecutionResult {
        guard script == .acceptedFinalizationWriteFailsOnce else {
            throw HermeticFixtureReviewLifecycleContractError.unsupportedOperation(
                script: script,
                operation: .acceptedFinalizationPersistence
            )
        }
        try HermeticFixtureReviewLifecycleRequestValidator
            .validateAcceptedFinalization(request)
        guard let assignmentID = request.journal.session.pendingCommitAssignmentID,
              let mutation = request.journal.mutations[assignmentID] else {
            throw HermeticFixtureReviewLifecycleContractError
                .acceptedFinalizationJournalMismatch
        }
        guard catalog.reviewLifecycleScripts.contains(script) else {
            throw HermeticFixtureReviewLifecycleContractError.unsupportedOperation(
                script: script,
                operation: .acceptedFinalizationPersistence
            )
        }
        let transition = try await reviewLifecycleStateStore
            .advanceAcceptedFinalization(
                script,
                binding: .acceptedFinalization(
                    HermeticFixtureReviewAcceptedFinalizationBinding(
                        request: request
                    )
                )
            )
        let result: HermeticFixtureReviewLifecycleExecutionResult
        switch transition {
        case .failed(let attemptCount):
            result = HermeticFixtureReviewLifecycleExecutionResult(
                script: script,
                terminal: .writeFailedLocally,
                attemptCount: attemptCount,
                recoveryAction: .finishOnDevice
            )
        case .persisted(let attemptCount):
            result = HermeticFixtureReviewLifecycleExecutionResult(
                script: script,
                terminal: .persisted,
                attemptCount: attemptCount
            )
        case .alreadyPersisted(let attemptCount):
            result = HermeticFixtureReviewLifecycleExecutionResult(
                script: script,
                terminal: .alreadyPersisted,
                attemptCount: attemptCount
            )
        }
        await reviewLifecycleMutationRecorder.record(
            HermeticFixtureReviewLifecycleMutationRecord(
                script: script,
                operation: .acceptedFinalizationPersistence,
                terminal: result.terminal,
                attemptCount: result.attemptCount,
                assignmentID: assignmentID,
                createdAt: mutation.payload.createdAt
            )
        )
        return result
    }

    /// Reports bounded durable state without executing another lifecycle operation.
    public func reviewLifecycleConsumptionState(
        for script: HermeticFixtureReviewLifecycleScript
    ) async throws -> HermeticFixtureReviewLifecycleConsumptionState {
        guard script == .acceptedFinalizationWriteFailsOnce,
              catalog.reviewLifecycleScripts.contains(script) else {
            throw HermeticFixtureReviewLifecycleContractError.unsupportedOperation(
                script: script,
                operation: script == .acceptedFinalizationWriteFailsOnce
                    ? .acceptedFinalizationPersistence
                    : .generationTransitionBinding
            )
        }
        return HermeticFixtureReviewLifecycleConsumptionState(
            attemptCount: try await reviewLifecycleStateStore.attemptCount(for: script)
        )
    }

    /// Returns process-local, redacted evidence for fixture Review lifecycle boundaries.
    public func reviewLifecycleMutationRecords()
        async -> [HermeticFixtureReviewLifecycleMutationRecord] {
        await reviewLifecycleMutationRecorder.records()
    }

    /// Executes the picker-to-study persistence boundary without production storage.
    ///
    /// The caller must present the exact run/account scope issued to this executor and
    /// the initial-session capability. A wrong scope or replacement capability fails
    /// before durable script state changes.
    public func executeLessonInitialSessionPersistence(
        _ script: HermeticFixtureLessonInitialSessionScript,
        expectedScope: FixtureAccountScope,
        capability: HermeticFixtureLessonSessionPersistenceCapability
    ) async throws -> HermeticFixtureLessonInitialSessionExecutionResult {
        guard expectedScope == scope else {
            throw HermeticFixtureScriptContractError.fixtureScopeMismatch
        }
        guard capability == .createInitialSession else {
            throw HermeticFixtureScriptContractError
                .unsupportedLessonInitialSessionCapability(capability.rawValue)
        }
        let resolved = try resolve(.lessonInitialSession(script))
        let state = script.makeDeterministicState()
        guard HermeticFixtureLessonInitialSessionValidator.isCoherent(state) else {
            throw HermeticFixtureScriptContractError.invalidLessonInitialSessionState
        }
        let binding = try HermeticFixtureLessonSessionCanonicalizer.binding(
            contentVersion: HermeticFixtureLessonInitialSessionScript.contentVersion,
            session: state.session
        )

        let transition: HermeticFixtureBoundedPersistenceTransition
        switch script {
        case .initialSaveFailsOnce:
            transition = try await stateStore.failOnceThenPreparePersistence(
                for: resolved.stateKey,
                binding: binding
            )
        case .successfulControl:
            transition = try await stateStore.preparePersistenceOnce(
                for: resolved.stateKey,
                binding: binding
            )
        }
        let terminal: HermeticFixtureLessonInitialSessionTerminal
        let attemptCount: Int
        switch transition {
        case .failed(let count):
            terminal = .initialSaveFailed
            attemptCount = count
        case .awaitingConfirmation(let count):
            terminal = .awaitingDurableConfirmation
            attemptCount = count
        case .confirmationRequired(let count):
            terminal = .durableConfirmationRequired
            attemptCount = count
        }
        return HermeticFixtureLessonInitialSessionExecutionResult(
            script: script,
            state: state,
            terminal: terminal,
            consumption: try lessonInitialSessionConsumptionState(
                script: script,
                attemptCount: attemptCount
            ),
            contentVersion: HermeticFixtureLessonInitialSessionScript.contentVersion
        )
    }

    /// Confirms durability only from exact session bytes reloaded after a fixture-store insert.
    public func acknowledgeLessonInitialSessionPersistence(
        _ script: HermeticFixtureLessonInitialSessionScript,
        expectedScope: FixtureAccountScope,
        capability: HermeticFixtureLessonSessionPersistenceCapability,
        proof: HermeticFixtureLessonSessionDurableProof?
    ) async throws -> HermeticFixtureLessonInitialSessionExecutionResult {
        guard expectedScope == scope else {
            throw HermeticFixtureScriptContractError.fixtureScopeMismatch
        }
        guard capability == .createInitialSession else {
            throw HermeticFixtureScriptContractError
                .unsupportedLessonInitialSessionCapability(capability.rawValue)
        }
        guard let proof else {
            throw HermeticFixtureScriptContractError
                .lessonInitialSessionDurableConfirmationMissing
        }
        let resolved = try resolve(.lessonInitialSession(script))
        let state = script.makeDeterministicState()
        guard HermeticFixtureLessonInitialSessionValidator.isCoherent(state) else {
            throw HermeticFixtureScriptContractError.invalidLessonInitialSessionState
        }
        guard proof.scope == scope else {
            throw HermeticFixtureScriptContractError.fixtureScopeMismatch
        }
        let currentBinding = try HermeticFixtureLessonSessionCanonicalizer.binding(
            contentVersion: HermeticFixtureLessonInitialSessionScript.contentVersion,
            session: state.session
        )
        guard proof.binding == currentBinding else {
            throw HermeticFixtureScriptContractError.lessonInitialSessionSnapshotMismatch
        }
        let pendingCount: Int
        let confirmedCount: Int
        switch script {
        case .initialSaveFailsOnce:
            pendingCount = 2
            confirmedCount = 3
        case .successfulControl:
            pendingCount = 1
            confirmedCount = 2
        }
        let newlyConfirmed = try await stateStore.acknowledgePreparedPersistence(
            for: resolved.stateKey,
            proof: proof,
            lessonSessionStorageKey: lessonSessionStore.storageKey,
            pendingAttemptCount: pendingCount,
            confirmedAttemptCount: confirmedCount
        )
        return HermeticFixtureLessonInitialSessionExecutionResult(
            script: script,
            state: state,
            terminal: newlyConfirmed ? .persisted : .alreadyPersisted,
            consumption: try lessonInitialSessionConsumptionState(
                script: script,
                attemptCount: confirmedCount
            ),
            contentVersion: HermeticFixtureLessonInitialSessionScript.contentVersion
        )
    }

    /// Reports the durable bounded state without consuming failure or persistence.
    public func lessonInitialSessionConsumptionState(
        for script: HermeticFixtureLessonInitialSessionScript,
        expectedScope: FixtureAccountScope
    ) async throws -> HermeticFixtureLessonInitialSessionConsumptionState {
        guard expectedScope == scope else {
            throw HermeticFixtureScriptContractError.fixtureScopeMismatch
        }
        let resolved = try resolve(.lessonInitialSession(script))
        let attemptCount = try await stateStore.attemptCount(for: resolved.stateKey)
        return try lessonInitialSessionConsumptionState(
            script: script,
            attemptCount: attemptCount
        )
    }

    private func lessonInitialSessionConsumptionState(
        script: HermeticFixtureLessonInitialSessionScript,
        attemptCount: Int
    ) throws -> HermeticFixtureLessonInitialSessionConsumptionState {
        let failureConsumed: Bool
        let sessionPersisted: Bool
        switch script {
        case .initialSaveFailsOnce:
            guard (0...3).contains(attemptCount) else {
                throw HermeticFixtureScriptContractError.corruptRunState
            }
            failureConsumed = attemptCount >= 1
            sessionPersisted = attemptCount >= 3
        case .successfulControl:
            guard (0...2).contains(attemptCount) else {
                throw HermeticFixtureScriptContractError.corruptRunState
            }
            failureConsumed = false
            sessionPersisted = attemptCount >= 2
        }
        return HermeticFixtureLessonInitialSessionConsumptionState(
            attemptCount: attemptCount,
            failureConsumed: failureConsumed,
            confirmationPending: attemptCount > 0 && !sessionPersisted &&
                (!failureConsumed || attemptCount > 1),
            sessionPersisted: sessionPersisted,
            logicalPersistenceCount: sessionPersisted ? 1 : 0
        )
    }

    /// Explicitly clears this executor's run-and-account attempt state.
    public func resetRunScopedState() async {
        armedReleaseKeys.removeAll()
        firstRequestHoldReservations.removeAll()
        responseLostDispatchReservations.removeAll()
        let waiters = releaseWaiters.values.flatMap { $0 }
        releaseWaiters.removeAll()
        for waiter in waiters {
            waiter.continuation.resume(throwing: CancellationError())
        }
        await stateStore.resetRunScopedState()
        await reviewLifecycleStateStore.resetRunScopedState()
    }

    private func acquireReleaseIfNeeded(
        _ resolved: HermeticFixtureResolvedScript
    ) async throws -> ReleaseLease? {
        let ownsFirstRequestReservation = try await reserveFirstRequestHoldIfNeeded(resolved)
        guard resolved.gate == .heldUntilReleased else { return nil }
        if case .genericMutation(let script, _) = resolved,
           script.behavior == .holdFirstRequest,
           !ownsFirstRequestReservation {
            return nil
        }
        let key = resolved.stateKey
        let waiterID = UUID()
        var consumedPermit = false
        do {
            try Task.checkCancellation()
            if armedReleaseKeys.remove(key) != nil {
                consumedPermit = true
                try Task.checkCancellation()
                return ReleaseLease(
                    key: key,
                    consumedPermit: true,
                    ownsFirstRequestReservation: ownsFirstRequestReservation
                )
            }
            consumedPermit = try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation {
                    (continuation: CheckedContinuation<Bool, any Error>) in
                    if Task.isCancelled {
                        continuation.resume(throwing: CancellationError())
                    } else if armedReleaseKeys.remove(key) != nil {
                        continuation.resume(returning: true)
                    } else {
                        releaseWaiters[key, default: []].append(ReleaseWaiter(
                            id: waiterID,
                            continuation: continuation
                        ))
                    }
                }
            } onCancel: {
                Task { await self.cancelReleaseWaiter(id: waiterID, key: key) }
            }
            try Task.checkCancellation()
            return ReleaseLease(
                key: key,
                consumedPermit: consumedPermit,
                ownsFirstRequestReservation: ownsFirstRequestReservation
            )
        } catch {
            if consumedPermit {
                armedReleaseKeys.insert(key)
            }
            if ownsFirstRequestReservation {
                firstRequestHoldReservations.remove(key)
            }
            throw error
        }
    }

    private func cancelReleaseWaiter(
        id: UUID,
        key: HermeticFixtureScriptStateKey
    ) {
        guard var waiters = releaseWaiters[key],
              let index = waiters.firstIndex(where: { $0.id == id }) else {
            return
        }
        let waiter = waiters.remove(at: index)
        if waiters.isEmpty {
            releaseWaiters.removeValue(forKey: key)
        } else {
            releaseWaiters[key] = waiters
        }
        waiter.continuation.resume(throwing: CancellationError())
    }

    private func reserveFirstRequestHoldIfNeeded(
        _ resolved: HermeticFixtureResolvedScript
    ) async throws -> Bool {
        guard case .genericMutation(let script, _) = resolved,
              script.behavior == .holdFirstRequest else {
            return false
        }
        guard try await stateStore.attemptCount(for: resolved.stateKey) == 0 else {
            return false
        }
        guard firstRequestHoldReservations.insert(resolved.stateKey).inserted else {
            throw HermeticFixtureScriptContractError.firstRequestHoldAlreadyReserved(
                resolved.stateKey.storageIdentifier
            )
        }
        return true
    }

    private func canRelease(
        _ resolved: HermeticFixtureResolvedScript
    ) async throws -> Bool {
        guard resolved.gate == .heldUntilReleased else { return false }
        guard case .genericMutation(let script, _) = resolved,
              script.behavior == .holdFirstRequest else {
            return true
        }
        return try await stateStore.attemptCount(for: resolved.stateKey) == 0
    }

    private func finish(_ lease: ReleaseLease?) {
        guard let lease else { return }
        if lease.ownsFirstRequestReservation {
            firstRequestHoldReservations.remove(lease.key)
        }
    }

    private func rollback(_ lease: ReleaseLease?) {
        guard let lease else { return }
        if lease.consumedPermit {
            armedReleaseKeys.insert(lease.key)
        }
        if lease.ownsFirstRequestReservation {
            firstRequestHoldReservations.remove(lease.key)
        }
    }
}
