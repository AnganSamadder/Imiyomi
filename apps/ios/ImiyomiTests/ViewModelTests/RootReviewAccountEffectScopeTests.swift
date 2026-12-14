import XCTest
import WaniKaniCore
@testable import WaniKani

@MainActor
final class RootReviewAccountEffectScopeTests: XCTestCase {
    func test_performAfterDraining_whenSubmissionIsHeld_waitsBeforeAuthenticationTransition()
        async throws {
        let generation = ReviewSessionEffectGeneration(rawValue: 106)
        let scope = TestRootReviewAccountEffectScope(generation: generation)
        let heldSubmission = try XCTUnwrap(scope.lifecycle.acquire(.submission))
        let barrier = RootReviewAccountEffectBarrier()
        var currentScope: (any RootReviewAccountEffectScopeProtocol)? = scope
        var transitionCallCount = 0

        let transition = Task { @MainActor in
            await barrier.performAfterDraining(
                scope: scope,
                currentScope: { currentScope },
                expectedGeneration: generation
            ) {
                transitionCallCount += 1
                return true
            }
        }
        await Task.yield()

        XCTAssertEqual(transitionCallCount, 0)
        XCTAssertNil(scope.lifecycle.acquire(.subjectRead))

        scope.lifecycle.release(heldSubmission)
        let result = await transition.value

        XCTAssertEqual(result, .performed(true))
        XCTAssertEqual(transitionCallCount, 1)
        currentScope = nil
    }

    func test_performAfterDraining_whenRegisteredGenerationDiffers_failsClosed() async {
        let actual = ReviewSessionEffectGeneration(rawValue: 106)
        let expected = ReviewSessionEffectGeneration(rawValue: 107)
        let scope = TestRootReviewAccountEffectScope(generation: actual)
        let barrier = RootReviewAccountEffectBarrier()
        var transitionCallCount = 0

        let result = await barrier.performAfterDraining(
            scope: scope,
            currentScope: { scope },
            expectedGeneration: expected
        ) {
            transitionCallCount += 1
            return true
        }

        XCTAssertEqual(
            result,
            .blocked(.generationMismatch(expected: expected, actual: actual))
        )
        XCTAssertEqual(transitionCallCount, 0)
    }

    func test_performAfterDraining_whenAuthenticatedRootHasNoScope_failsClosed() async {
        let expected = ReviewSessionEffectGeneration(rawValue: 106)
        let barrier = RootReviewAccountEffectBarrier()
        var transitionCallCount = 0

        let result = await barrier.performAfterDraining(
            scope: nil,
            currentScope: { nil },
            expectedGeneration: expected
        ) {
            transitionCallCount += 1
            return true
        }

        XCTAssertEqual(result, .blocked(.missingScope(expected: expected)))
        XCTAssertEqual(transitionCallCount, 0)
    }

    func test_performAfterDraining_whenDrainReportsAnotherGeneration_failsClosed() async {
        let expected = ReviewSessionEffectGeneration(rawValue: 106)
        let actual = ReviewSessionEffectGeneration(rawValue: 105)
        let lifecycle = ReviewSessionEffectLifecycle(generation: actual)
        let proof = await lifecycle.closeAcquisitionAndDrainWithProof {}
        let scope = StubRootReviewAccountEffectScope(
            generation: expected,
            proof: proof,
            proofOwner: lifecycle
        )
        let barrier = RootReviewAccountEffectBarrier()
        var transitionCallCount = 0

        let result = await barrier.performAfterDraining(
            scope: scope,
            currentScope: { scope },
            expectedGeneration: expected
        ) {
            transitionCallCount += 1
            return true
        }

        XCTAssertEqual(
            result,
            .blocked(.drainGenerationMismatch(expected: expected, actual: actual))
        )
        XCTAssertEqual(transitionCallCount, 0)
    }

    func test_performAfterDraining_whenScopeIsReplacedWhileWaiting_failsClosed()
        async throws {
        let oldGeneration = ReviewSessionEffectGeneration(rawValue: 105)
        let newGeneration = ReviewSessionEffectGeneration(rawValue: 106)
        let oldScope = TestRootReviewAccountEffectScope(generation: oldGeneration)
        let heldSubmission = try XCTUnwrap(oldScope.lifecycle.acquire(.submission))
        let newScope = TestRootReviewAccountEffectScope(generation: newGeneration)
        let barrier = RootReviewAccountEffectBarrier()
        var currentScope: (any RootReviewAccountEffectScopeProtocol)? = oldScope
        var transitionCallCount = 0

        let transition = Task { @MainActor in
            await barrier.performAfterDraining(
                scope: oldScope,
                currentScope: { currentScope },
                expectedGeneration: oldGeneration
            ) {
                transitionCallCount += 1
                return true
            }
        }
        await Task.yield()
        currentScope = newScope
        oldScope.lifecycle.release(heldSubmission)

        let result = await transition.value

        XCTAssertEqual(
            result,
            .blocked(.scopeReplaced(expected: oldGeneration, actual: newGeneration))
        )
        XCTAssertEqual(transitionCallCount, 0)
    }

    func test_performAfterDraining_whenSameGenerationProofComesFromAnotherLifecycle_failsClosed()
        async {
        let generation = ReviewSessionEffectGeneration(rawValue: 106)
        let foreignLifecycle = ReviewSessionEffectLifecycle(generation: generation)
        let foreignProof = await foreignLifecycle.closeAcquisitionAndDrainWithProof {}
        let scope = ForeignProofRootReviewAccountEffectScope(
            generation: generation,
            foreignProof: foreignProof
        )
        let barrier = RootReviewAccountEffectBarrier()
        var transitionCallCount = 0

        let result = await barrier.performAfterDraining(
            scope: scope,
            currentScope: { scope },
            expectedGeneration: generation
        ) {
            transitionCallCount += 1
            return true
        }

        XCTAssertEqual(result, .blocked(.drainProofNotOwned(expected: generation)))
        XCTAssertEqual(transitionCallCount, 0)
    }
}

@MainActor
private final class ForeignProofRootReviewAccountEffectScope:
    RootReviewAccountEffectScopeProtocol {
    let generation: ReviewSessionEffectGeneration
    let effectSnapshot: ReviewSessionEffectDrainSnapshot
    private let foreignProof: ReviewSessionEffectDrainProof

    init(
        generation: ReviewSessionEffectGeneration,
        foreignProof: ReviewSessionEffectDrainProof
    ) {
        self.generation = generation
        self.foreignProof = foreignProof
        effectSnapshot = foreignProof.snapshot
    }

    func cancelAndDrainAccountEffectsWithProof() async -> ReviewSessionEffectDrainProof {
        foreignProof
    }

    func owns(_ proof: ReviewSessionEffectDrainProof) -> Bool {
        false
    }
}

@MainActor
private final class StubRootReviewAccountEffectScope: RootReviewAccountEffectScopeProtocol {
    let generation: ReviewSessionEffectGeneration
    let effectSnapshot: ReviewSessionEffectDrainSnapshot
    private let proof: ReviewSessionEffectDrainProof
    private let proofOwner: ReviewSessionEffectLifecycle

    init(
        generation: ReviewSessionEffectGeneration,
        proof: ReviewSessionEffectDrainProof,
        proofOwner: ReviewSessionEffectLifecycle
    ) {
        self.generation = generation
        self.proof = proof
        self.proofOwner = proofOwner
        effectSnapshot = proof.snapshot
    }

    func cancelAndDrainAccountEffectsWithProof() async -> ReviewSessionEffectDrainProof {
        proof
    }

    func owns(_ proof: ReviewSessionEffectDrainProof) -> Bool {
        proofOwner.owns(proof)
    }
}

@MainActor
private final class TestRootReviewAccountEffectScope: RootReviewAccountEffectScopeProtocol {
    let generation: ReviewSessionEffectGeneration
    let lifecycle: ReviewSessionEffectLifecycle

    var effectSnapshot: ReviewSessionEffectDrainSnapshot {
        lifecycle.snapshot()
    }

    init(generation: ReviewSessionEffectGeneration) {
        self.generation = generation
        lifecycle = ReviewSessionEffectLifecycle(generation: generation)
    }

    func cancelAndDrainAccountEffectsWithProof() async -> ReviewSessionEffectDrainProof {
        await lifecycle.closeAcquisitionAndDrainWithProof {}
    }

    func owns(_ proof: ReviewSessionEffectDrainProof) -> Bool {
        lifecycle.owns(proof)
    }
}
