import XCTest
@testable import WaniKani

@MainActor
final class ReviewSessionEffectLifecycleTests: XCTestCase {
    func test_snapshot_whenAccountGenerationIsInjected_retainsExactGenerationThroughDrain() async throws {
        let expectedGeneration = ReviewSessionEffectGeneration(rawValue: 80)
        let lifecycle = ReviewSessionEffectLifecycle(generation: expectedGeneration)
        let submission = try XCTUnwrap(lifecycle.acquire(.submission))

        XCTAssertEqual(submission.generation, expectedGeneration)
        XCTAssertEqual(lifecycle.snapshot().closedGeneration, expectedGeneration)

        let drain = Task { @MainActor in
            await lifecycle.closeAcquisitionAndDrain {}
        }
        await Task.yield()
        lifecycle.release(submission)

        let drained = await drain.value
        XCTAssertTrue(drained.isDrained)
        XCTAssertEqual(drained.closedGeneration, expectedGeneration)
    }

    func test_closeAcquisitionAndDrain_cancelsOwnedTasksRejectsNewWorkAndWaitsForEveryLease() async throws {
        let lifecycle = ReviewSessionEffectLifecycle()
        let load = try XCTUnwrap(lifecycle.acquire(.load))
        let submission = try XCTUnwrap(lifecycle.acquire(.submission))
        var cancellationCount = 0

        let drain = Task { @MainActor in
            await lifecycle.closeAcquisitionAndDrain {
                cancellationCount += 1
            }
        }
        await Task.yield()

        XCTAssertNil(lifecycle.acquire(.subjectRead))
        XCTAssertEqual(cancellationCount, 1)
        XCTAssertEqual(lifecycle.snapshot().activeEffects[.load], 1)
        XCTAssertEqual(lifecycle.snapshot().activeEffects[.submission], 1)

        lifecycle.release(load)
        await Task.yield()
        XCTAssertEqual(lifecycle.snapshot().activeEffects[.submission], 1)

        lifecycle.release(submission)
        let drained = await drain.value
        XCTAssertTrue(drained.isDrained)
        XCTAssertEqual(cancellationCount, 1)
    }

    func test_closeAcquisitionAndDrain_whenRepeated_isIdempotentAndKeepsAcquisitionClosed() async {
        let lifecycle = ReviewSessionEffectLifecycle()
        var cancellationCount = 0

        let first = await lifecycle.closeAcquisitionAndDrain { cancellationCount += 1 }
        let second = await lifecycle.closeAcquisitionAndDrain { cancellationCount += 1 }

        XCTAssertTrue(first.isDrained)
        XCTAssertEqual(second, first)
        XCTAssertEqual(cancellationCount, 1)
        XCTAssertNil(lifecycle.acquire(.visiblePersistence))
    }

    func test_closeAcquisitionAndDrainWithProof_sameGenerationDifferentLifecycles_cannotForgeRetainedIdentity()
        async throws {
        let generation = ReviewSessionEffectGeneration(rawValue: 112)
        let retainedLifecycle = ReviewSessionEffectLifecycle(generation: generation)
        let replacementLifecycle = ReviewSessionEffectLifecycle(generation: generation)
        let heldSubmission = try XCTUnwrap(retainedLifecycle.acquire(.submission))

        let retainedDrain = Task { @MainActor in
            await retainedLifecycle.closeAcquisitionAndDrainWithProof {}
        }
        await Task.yield()
        XCTAssertNil(retainedLifecycle.acquire(.load))

        retainedLifecycle.release(heldSubmission)
        let retainedProof = await retainedDrain.value
        let retainedRetryProof = await retainedLifecycle.closeAcquisitionAndDrainWithProof {}
        let replacementProof = await replacementLifecycle.closeAcquisitionAndDrainWithProof {}

        XCTAssertTrue(retainedProof.snapshot.isDrained)
        XCTAssertEqual(retainedProof.snapshot.closedGeneration, generation)
        XCTAssertEqual(retainedRetryProof, retainedProof)
        XCTAssertEqual(replacementProof.snapshot.closedGeneration, generation)
        XCTAssertNotEqual(replacementProof, retainedProof)
    }
}
