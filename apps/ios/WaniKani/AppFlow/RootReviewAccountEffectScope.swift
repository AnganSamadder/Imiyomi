import SwiftUI
import WaniKaniCore

@MainActor
protocol RootReviewAccountEffectScopeProtocol: AnyObject {
    var generation: ReviewSessionEffectGeneration { get }
    var effectSnapshot: ReviewSessionEffectDrainSnapshot { get }

    func cancelAndDrainAccountEffectsWithProof() async -> ReviewSessionEffectDrainProof
    func owns(_ proof: ReviewSessionEffectDrainProof) -> Bool
}

enum RootReviewAccountEffectBarrierFailure: Equatable {
    case missingScope(expected: ReviewSessionEffectGeneration)
    case generationMismatch(
        expected: ReviewSessionEffectGeneration,
        actual: ReviewSessionEffectGeneration
    )
    case scopeReplaced(
        expected: ReviewSessionEffectGeneration,
        actual: ReviewSessionEffectGeneration?
    )
    case drainGenerationMismatch(
        expected: ReviewSessionEffectGeneration,
        actual: ReviewSessionEffectGeneration
    )
    case drainProofNotOwned(expected: ReviewSessionEffectGeneration)
    case effectsRemain(activeEffects: [ReviewSessionEffectKind: Int])
    case fixtureGenerationBindingRejected(RootReviewFixtureGenerationBindingFailure)
}

enum RootReviewAccountEffectBarrierResult: Equatable {
    case performed(Bool)
    case blocked(RootReviewAccountEffectBarrierFailure)
}

enum RootReviewFixtureGenerationBindingFailure: Error, Equatable {
    case unsupportedScript
    case scopeReplaced
    case generationMismatch
    case drainProofNotOwned
    case effectsRemain
}

struct RootReviewFixtureGenerationBindingRecord: Equatable {
    let script: HermeticFixtureReviewLifecycleScript
    let closedGeneration: ReviewSessionEffectGeneration
}

protocol RootReviewFixtureLifecycleRuntimeProviding {
    var rootReviewFixtureLifecycleRuntime: RootReviewFixtureLifecycleRuntime? { get }
}

/// App-owned authority for the fixture generation-transition boundary.
///
/// The runtime never accepts copied integers or Boolean claims. The barrier passes the
/// opaque proof returned by the retained Review lifecycle directly into this adapter.
final class RootReviewFixtureLifecycleRuntime: @unchecked Sendable {
    let script: HermeticFixtureReviewLifecycleScript
    let executor: HermeticFixtureScriptExecutor

    private var recordedGenerationBindings: [RootReviewFixtureGenerationBindingRecord] = []

    init(
        script: HermeticFixtureReviewLifecycleScript,
        executor: HermeticFixtureScriptExecutor
    ) {
        self.script = script
        self.executor = executor
    }

    var requiresGenerationBinding: Bool {
        script == .generationTransitionRequiresExactBinding
    }

    @MainActor
    func bindGenerationTransition(
        scope: any RootReviewAccountEffectScopeProtocol,
        currentScope: @MainActor () -> (any RootReviewAccountEffectScopeProtocol)?,
        expectedGeneration: ReviewSessionEffectGeneration,
        proof: ReviewSessionEffectDrainProof
    ) -> Result<RootReviewFixtureGenerationBindingRecord, RootReviewFixtureGenerationBindingFailure> {
        guard requiresGenerationBinding else {
            return .failure(.unsupportedScript)
        }
        guard let retainedScope = currentScope(), retainedScope === scope else {
            return .failure(.scopeReplaced)
        }
        guard scope.generation == expectedGeneration,
              proof.snapshot.closedGeneration == expectedGeneration else {
            return .failure(.generationMismatch)
        }
        guard scope.owns(proof) else {
            return .failure(.drainProofNotOwned)
        }
        guard proof.snapshot.isDrained else {
            return .failure(.effectsRemain)
        }
        let record = RootReviewFixtureGenerationBindingRecord(
            script: script,
            closedGeneration: proof.snapshot.closedGeneration
        )
        recordedGenerationBindings.append(record)
        return .success(record)
    }

    @MainActor
    func generationBindingRecords() -> [RootReviewFixtureGenerationBindingRecord] {
        recordedGenerationBindings
    }
}

@MainActor
final class RootReviewAccountEffectScope: RootReviewAccountEffectScopeProtocol {
    let generation: ReviewSessionEffectGeneration
    let viewModel: ReviewSessionViewModel

    private let lifecycle: ReviewSessionEffectLifecycle

    var effectSnapshot: ReviewSessionEffectDrainSnapshot {
        lifecycle.snapshot()
    }

    init(
        container: any AppContainerProtocol,
        generation: ReviewSessionEffectGeneration
    ) {
        let lifecycle = ReviewSessionEffectLifecycle(generation: generation)
        let viewModel = container.makeReviewsViewModel(effectLifecycle: lifecycle)
        precondition(
            viewModel.accountEffectGeneration == generation,
            "The retained Review view model must use the root-issued account generation."
        )
        self.generation = generation
        self.lifecycle = lifecycle
        self.viewModel = viewModel
    }

    func cancelAndDrainAccountEffectsWithProof() async -> ReviewSessionEffectDrainProof {
        await viewModel.cancelAndDrainAccountEffectsWithProof()
    }

    func owns(_ proof: ReviewSessionEffectDrainProof) -> Bool {
        lifecycle.owns(proof)
    }
}

@MainActor
final class RootReviewAccountEffectBarrier {
    func performAfterDraining(
        scope: (any RootReviewAccountEffectScopeProtocol)?,
        currentScope: @MainActor () -> (any RootReviewAccountEffectScopeProtocol)?,
        expectedGeneration: ReviewSessionEffectGeneration,
        fixtureLifecycleRuntime: RootReviewFixtureLifecycleRuntime? = nil,
        transition: @MainActor () -> Bool,
        afterTransition: @MainActor (Bool) -> Void = { _ in }
    ) async -> RootReviewAccountEffectBarrierResult {
        guard let scope else {
            return .blocked(.missingScope(expected: expectedGeneration))
        }
        guard scope.generation == expectedGeneration else {
            return .blocked(.generationMismatch(
                expected: expectedGeneration,
                actual: scope.generation
            ))
        }

        let drainProof = await scope.cancelAndDrainAccountEffectsWithProof()
        guard let retainedScope = currentScope(), retainedScope === scope else {
            return .blocked(.scopeReplaced(
                expected: expectedGeneration,
                actual: currentScope()?.generation
            ))
        }
        guard scope.owns(drainProof) else {
            return .blocked(.drainProofNotOwned(expected: expectedGeneration))
        }
        let drainSnapshot = drainProof.snapshot
        guard drainSnapshot.closedGeneration == expectedGeneration else {
            return .blocked(.drainGenerationMismatch(
                expected: expectedGeneration,
                actual: drainSnapshot.closedGeneration
            ))
        }
        guard drainSnapshot.isDrained else {
            return .blocked(.effectsRemain(activeEffects: drainSnapshot.activeEffects))
        }
        if let fixtureLifecycleRuntime,
           fixtureLifecycleRuntime.requiresGenerationBinding {
            switch fixtureLifecycleRuntime.bindGenerationTransition(
                scope: scope,
                currentScope: currentScope,
                expectedGeneration: expectedGeneration,
                proof: drainProof
            ) {
            case .success:
                break
            case .failure(let failure):
                return .blocked(.fixtureGenerationBindingRejected(failure))
            }
        }
        let didTransition = transition()
        afterTransition(didTransition)
        return .performed(didTransition)
    }
}

@MainActor
final class RootReviewAccountEffectCoordinator: ObservableObject {
    @Published private(set) var activeScope: RootReviewAccountEffectScope?

    private let container: any AppContainerProtocol
    private let barrier = RootReviewAccountEffectBarrier()
    private let fixtureLifecycleRuntime: RootReviewFixtureLifecycleRuntime?
    private var activeAccountRevision: Int?
    private var nextScopeOrdinal: UInt32 = 0

    init(container: any AppContainerProtocol) {
        self.container = container
        fixtureLifecycleRuntime = (
            container as? any RootReviewFixtureLifecycleRuntimeProviding
        )?.rootReviewFixtureLifecycleRuntime
    }

    var activeGeneration: ReviewSessionEffectGeneration? {
        activeScope?.generation
    }

    func isActiveAccount(revision: Int) -> Bool {
        activeScope != nil && activeAccountRevision == revision
    }

    func activateAccount(revision: Int) {
        if activeScope != nil {
            precondition(
                activeAccountRevision == revision,
                "A Review scope must be drained before another account is activated."
            )
            return
        }
        activeAccountRevision = revision
        activeScope = makeScope(accountRevision: revision)
    }

    func requireActiveScope() -> RootReviewAccountEffectScope {
        guard let activeScope else {
            preconditionFailure("An authenticated app root requires an active Review scope.")
        }
        return activeScope
    }

    func performAfterDraining(
        expectedGeneration: ReviewSessionEffectGeneration,
        accountRevisionAfterTransition: @MainActor () -> Int,
        transition: @MainActor () -> Bool
    ) async -> RootReviewAccountEffectBarrierResult {
        let scope = activeScope
        let admittedRevision = activeAccountRevision
        return await barrier.performAfterDraining(
            scope: scope,
            currentScope: { [weak self] in self?.activeScope },
            expectedGeneration: expectedGeneration,
            fixtureLifecycleRuntime: fixtureLifecycleRuntime,
            transition: transition,
            afterTransition: { [self] didTransition in
                if didTransition || admittedRevision != accountRevisionAfterTransition() {
                    activeScope = nil
                    activeAccountRevision = nil
                } else {
                    replaceDrainedScope(
                        expectedGeneration: expectedGeneration,
                        accountRevision: accountRevisionAfterTransition()
                    )
                }
            }
        )
    }

    private func replaceDrainedScope(
        expectedGeneration: ReviewSessionEffectGeneration,
        accountRevision: Int
    ) {
        let scope = requireScope(expectedGeneration: expectedGeneration)
        precondition(
            scope.effectSnapshot.isDrained,
            "A failed authentication transition may replace only a drained Review scope."
        )
        activeAccountRevision = accountRevision
        activeScope = makeScope(accountRevision: accountRevision)
    }

    func cancelAndClearAccountScope() async {
        guard let scope = activeScope else { return }
        let proof = await scope.cancelAndDrainAccountEffectsWithProof()
        guard activeScope === scope else { return }
        precondition(
            scope.owns(proof),
            "An externally closed account returned foreign Review drain evidence."
        )
        let snapshot = proof.snapshot
        precondition(
            snapshot.closedGeneration == scope.generation && snapshot.isDrained,
            "An externally closed account left undrained Review effects."
        )
        activeScope = nil
        activeAccountRevision = nil
    }

    private func requireScope(
        expectedGeneration: ReviewSessionEffectGeneration
    ) -> RootReviewAccountEffectScope {
        let scope = requireActiveScope()
        precondition(
            scope.generation == expectedGeneration,
            "The Review account generation changed before scope retirement."
        )
        return scope
    }

    private func makeScope(accountRevision: Int) -> RootReviewAccountEffectScope {
        precondition(accountRevision >= 0, "Account revisions must be nonnegative.")
        let revision = UInt64(accountRevision)
        precondition(
            revision <= UInt64(UInt32.max),
            "Account revision exhausted the Review effect-generation namespace."
        )
        precondition(
            nextScopeOrdinal < UInt32.max,
            "Review effect-scope ordinals must not wrap."
        )
        nextScopeOrdinal += 1
        let generation = ReviewSessionEffectGeneration(
            rawValue: (revision << 32) | UInt64(nextScopeOrdinal)
        )
        return RootReviewAccountEffectScope(container: container, generation: generation)
    }
}
