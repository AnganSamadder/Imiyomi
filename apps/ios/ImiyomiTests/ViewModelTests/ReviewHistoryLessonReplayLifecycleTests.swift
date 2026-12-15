import Combine
import XCTest
@testable import WaniKani

@MainActor
final class ReviewHistoryLessonReplayLifecycleTests: XCTestCase {
    func test_closure_notifiesAfterAcquisitionClosesBeforeCancellationAndHeldDrain() async throws {
        let generation = ReviewSessionEffectGeneration(rawValue: 81)
        let lifecycle = ReviewSessionEffectLifecycle(generation: generation)
        let held = try XCTUnwrap(lifecycle.acquire(.submission))
        let notified = expectation(description: "Acquisition closed")
        var events: [String] = []
        let observation = lifecycle.observeClosure {
            XCTAssertFalse(lifecycle.isAcceptingEffects)
            XCTAssertNil(lifecycle.acquire(.subjectRead))
            XCTAssertEqual(lifecycle.snapshot().closedGeneration, generation)
            XCTAssertEqual(lifecycle.snapshot().activeEffects[.submission], 1)
            events.append("closed")
            notified.fulfill()
        }
        let drain = Task {
            await lifecycle.closeAcquisitionAndDrain {
                events.append("cancel")
            }
        }
        await fulfillment(of: [notified], timeout: 1)
        XCTAssertEqual(events, ["closed", "cancel"])
        XCTAssertFalse(lifecycle.snapshot().isDrained)
        lifecycle.release(held)
        let result = await drain.value
        XCTAssertTrue(result.isDrained)
        XCTAssertEqual(result.closedGeneration, generation)
        observation.cancel()
    }

    func test_closure_lateRegistrationRunsImmediatelyAndRepeatedCloseDoesNotRenotify() async {
        let lifecycle = ReviewSessionEffectLifecycle()
        var earlyCount = 0
        var lateCount = 0
        var cancellationCount = 0
        let early = lifecycle.observeClosure { earlyCount += 1 }
        _ = await lifecycle.closeAcquisitionAndDrain { cancellationCount += 1 }
        let late = lifecycle.observeClosure { lateCount += 1 }
        XCTAssertEqual(lateCount, 1)
        _ = await lifecycle.closeAcquisitionAndDrainWithProof { cancellationCount += 1 }
        XCTAssertEqual(earlyCount, 1)
        XCTAssertEqual(lateCount, 1)
        XCTAssertEqual(cancellationCount, 1)
        early.cancel()
        late.cancel()
    }

    func test_closure_observersMayCancelAndRegisterReentrantly() async {
        let lifecycle = ReviewSessionEffectLifecycle()
        var observation: AnyCancellable?
        var lateObservation: AnyCancellable?
        var earlyCount = 0
        var lateCount = 0
        observation = lifecycle.observeClosure {
            earlyCount += 1
            observation?.cancel()
            lateObservation = lifecycle.observeClosure { lateCount += 1 }
        }
        _ = await lifecycle.closeAcquisitionAndDrain {}
        _ = await lifecycle.closeAcquisitionAndDrain {}
        XCTAssertEqual(earlyCount, 1)
        XCTAssertEqual(lateCount, 1)
        observation = nil
        lateObservation?.cancel()
    }

    func test_closure_cancelledObserverIsRemovedAndDoesNotRetainItsCapture() async {
        let lifecycle = ReviewSessionEffectLifecycle()
        var calls = 0
        var capture: LifetimeProbe? = LifetimeProbe()
        weak var weakCapture = capture
        let observation = lifecycle.observeClosure { [capture] in
            XCTAssertNotNil(capture)
            calls += 1
        }
        capture = nil
        XCTAssertNotNil(weakCapture)
        observation.cancel()
        XCTAssertNil(weakCapture)
        _ = await lifecycle.closeAcquisitionAndDrain {}
        XCTAssertEqual(calls, 0)
    }

    func test_viewModel_plainDrainForwardsAuthoritativeClosureWhileLeaseIsHeld() async throws {
        try await assertViewModelClosureUsesLifecycle(withProof: false)
    }

    func test_viewModel_proofDrainForwardsAuthoritativeClosureWhileLeaseIsHeld() async throws {
        try await assertViewModelClosureUsesLifecycle(withProof: true)
    }

    func test_viewModel_externalLifecycleClosureAndAlreadyClosedRegistrationAreAuthoritative() async {
        let lifecycle = ReviewSessionEffectLifecycle()
        let model = makeReviewModel(lifecycle)
        var closures = 0
        var publications = 0
        let notification = model.objectWillChange.sink { publications += 1 }
        let observation = model.observeAccountEffectClosure { closures += 1 }
        XCTAssertFalse(model.areAccountEffectsClosed)
        _ = await lifecycle.closeAcquisitionAndDrain {}
        XCTAssertTrue(model.areAccountEffectsClosed)
        XCTAssertEqual(closures, 1)
        XCTAssertEqual(publications, 1)
        let late = model.observeAccountEffectClosure { closures += 1 }
        XCTAssertEqual(closures, 2)
        let alreadyClosedModel = makeReviewModel(lifecycle)
        XCTAssertTrue(alreadyClosedModel.areAccountEffectsClosed)
        notification.cancel()
        observation.cancel()
        late.cancel()
    }

    func test_viewModel_closureForwardingDoesNotKeepModelAlive() async {
        let lifecycle = ReviewSessionEffectLifecycle()
        var model: ReviewSessionViewModel? = makeReviewModel(lifecycle)
        weak var weakModel = model
        model = nil
        XCTAssertNil(weakModel)
        _ = await lifecycle.closeAcquisitionAndDrain {}
    }

    private func assertViewModelClosureUsesLifecycle(withProof: Bool) async throws {
        let generation = ReviewSessionEffectGeneration(rawValue: 82)
        let lifecycle = ReviewSessionEffectLifecycle(generation: generation)
        let held = try XCTUnwrap(lifecycle.acquire(.load))
        let model = makeReviewModel(lifecycle)
        let notified = expectation(description: "Review forwarded closure")
        var closures = 0
        let observation = model.observeAccountEffectClosure {
            closures += 1
            XCTAssertTrue(model.areAccountEffectsClosed)
            XCTAssertEqual(model.accountEffectGeneration, generation)
            notified.fulfill()
        }
        let drain = Task {
            if withProof {
                return (await model.cancelAndDrainAccountEffectsWithProof()).snapshot
            }
            return await model.cancelAndDrainAccountEffects()
        }
        await fulfillment(of: [notified], timeout: 1)
        XCTAssertFalse(lifecycle.snapshot().isDrained)
        XCTAssertTrue(model.areAccountEffectsClosed)
        lifecycle.release(held)
        let result = await drain.value
        XCTAssertTrue(result.isDrained)
        XCTAssertEqual(result.closedGeneration, generation)
        _ = await model.cancelAndDrainAccountEffects()
        XCTAssertEqual(closures, 1)
        observation.cancel()
    }

    private func makeReviewModel(_ lifecycle: ReviewSessionEffectLifecycle) -> ReviewSessionViewModel {
        ReviewSessionViewModel(
            reviewSessionRepository: MockReviewSessionRepository(),
            subjectDetailRepository: MockSubjectDetailRepository(),
            subjectRelationsRepository: MockSubjectRelationsRepository(),
            studyMaterialRepository: MockStudyMaterialRepository(),
            effectLifecycle: lifecycle
        )
    }
}

private final class LifetimeProbe {}
