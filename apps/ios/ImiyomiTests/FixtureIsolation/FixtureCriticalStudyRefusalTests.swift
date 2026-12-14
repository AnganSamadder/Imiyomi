import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct FixtureCriticalStudyRefusalTests {
    private let projectionKey = "FixtureAccount.confirmedProjection.v1"
    private let unavailableReason = "This critical-items fixture supports initial statistics and read-only inspection only. Lessons and Reviews are unavailable until their confirmed statistics results are defined."

    @Test("Critical study exposes its limitation and refuses acceptance without changing account or recovery data")
    func criticalStudyRefusesBeforeAcceptanceAndPublication() async throws {
        let runID = "critical-study-refusal-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let arguments = [
            "-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", FixtureAccountScenario.criticalItems.rawValue
        ]
        let environment = [
            "WANIKANI_UI_TEST_RUN_ID": runID,
            "WANIKANI_UI_TESTING": "1",
            "WANIKANI_NETWORK_DENY_ALL": "1"
        ]
        #expect(NetworkRequestPolicy.resolved(arguments: arguments, environment: environment) == .denyAll)
        let runtime = RootAppRuntime.make(
            arguments: arguments, environment: environment,
            makeProductionRuntime: {
                preconditionFailure("Critical study refusal must never construct production dependencies.")
            }
        )
        let container = try #require(runtime.container as? UITestDashboardAppContainer)
        let store = try #require(container.accountProjection)
        try #require(container.studyProfile?.accountKind == FixtureAccountScenario.criticalItems.rawValue)
        let suite = "WaniKani.Fixtures.Account.\(runID)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let reviewRepository = container.makeFixtureReviewSessionRepository()
        let lessonRepository = container.makeFixtureLessonSessionRepository()

        // Supported metadata setup precedes every preservation baseline. These
        // valid recovery bytes remain opaque; this is not an accepted receipt.
        try await reviewRepository.saveReviewSession(.empty())
        let beforeLoads = try await capture(store: store, defaults: defaults, suite: suite)
        let lessons = container.makeLessonsViewModel()
        let reviews = container.makeReviewsViewModel()
        await lessons.load()
        await reviews.load()
        #expect(lessons.state == .failed(unavailableReason))
        let lessonFailure = try #require(lessons.queueFailure)
        #expect(lessonFailure.message == unavailableReason)
        #expect(lessonFailure.retryIsUnavailable)
        #expect(lessonFailure.allowsRetry(at: container.clock.date) == false)
        #expect(reviews.state == .failed(unavailableReason))
        #expect(reviews.loadUnavailableReason == unavailableReason)
        #expect(reviews.canRetryLoad(at: container.clock.date) == false)
        let beforeReviewRetry = try await capture(store: store, defaults: defaults, suite: suite)
        await reviews.retryLoad()
        #expect(reviews.state == .failed(unavailableReason))
        #expect(reviews.canRetryLoad(at: container.clock.date) == false)
        expectPreserved(try await capture(store: store, defaults: defaults, suite: suite),
                        baseline: beforeReviewRetry)
        lessons.retire()
        _ = await reviews.cancelAndDrainAccountEffects()

        let baseline = try await capture(store: store, defaults: defaults, suite: suite)
        // View-model settings/setup may write local metadata. They cannot alter
        // the account envelope, including statistics or existing recovery bytes.
        #expect(baseline.account == beforeLoads.account)
        #expect(baseline.envelope == beforeLoads.envelope)
        #expect(baseline.recovery == beforeLoads.recovery)
        let original = try #require(baseline.account.assignments.first { $0.id == 2301 })
        let studyDate = container.clock.date

        try await expectRefusal("Review start", store: store, defaults: defaults,
                                suite: suite, baseline: baseline) {
            _ = try await reviewRepository.startReviewSession()
        }
        try await expectRefusal("Review submission", store: store, defaults: defaults,
                                suite: suite, baseline: baseline) {
            _ = try await reviewRepository.submitReview(
                assignmentId: original.id, incorrectMeaningAnswers: 0,
                incorrectReadingAnswers: 0, createdAt: studyDate
            )
        }
        try await expectRefusal("Lesson completion", store: store, defaults: defaults,
                                suite: suite, baseline: baseline) {
            try await lessonRepository.completeLesson(assignmentID: original.id, startedAt: studyDate)
        }
        try await expectRefusal("Confirmed Lesson publication", store: store, defaults: defaults,
                                suite: suite, baseline: baseline) {
            try await store.publishConfirmedLesson(assignmentID: original.id, startedAt: studyDate)
        }

        // Deliberate typed inputs to the store boundary, not a real Review
        // submission, scheduled result, or fabricated durable acceptance receipt.
        let suppliedAssignment = AssignmentSnapshot(
            id: original.id, subjectID: original.subjectID, subjectType: original.subjectType,
            srsStage: 3, availableAt: nil, unlockedAt: original.unlockedAt,
            startedAt: original.startedAt, passedAt: original.passedAt,
            burnedAt: original.burnedAt, hidden: original.hidden
        )
        let suppliedReview = ReviewData(
            createdAt: studyDate, assignmentID: original.id, subjectID: original.subjectID,
            spacedRepetitionSystemID: 1, startingSRSStage: original.srsStage,
            endingSRSStage: suppliedAssignment.srsStage,
            incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0
        )
        try await expectRefusal("Confirmed Review finalization", store: store, defaults: defaults,
                                suite: suite, baseline: baseline) {
            try await store.finalizeConfirmedReview(
                assignment: suppliedAssignment, review: suppliedReview,
                reviewStateData: baseline.recovery
            )
        }
        expectNoStudyEffects(container)

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let restoredRuntime = RootAppRuntime.make(
            arguments: arguments, environment: environment,
            makeProductionRuntime: {
                preconditionFailure("Critical study restoration must never construct production dependencies.")
            }
        )
        let restored = try #require(restoredRuntime.container as? UITestDashboardAppContainer)
        let restoredStore = try #require(restored.accountProjection)
        let restoredState = try await capture(store: restoredStore, defaults: defaults, suite: suite)
        expectPreserved(restoredState, baseline: baseline)
        #expect(restored.studyProfile == container.studyProfile)
        expectNoStudyEffects(restored)
    }

    private struct PreservedState {
        let account: HermeticFixtureAccountProjection
        let envelope: Data
        let recovery: Data
        let domain: [String: Any]
    }

    private func capture(
        store: UITestFixtureAccountProjectionStore, defaults: UserDefaults, suite: String
    ) async throws -> PreservedState {
        let account = try await store.snapshot()
        let recovery = try #require(try await store.reviewStateData())
        let envelope = try #require(defaults.data(forKey: projectionKey))
        let domain = try #require(defaults.persistentDomain(forName: suite))
        return PreservedState(account: account, envelope: envelope, recovery: recovery, domain: domain)
    }

    private func expectRefusal(
        _ operationName: String,
        store: UITestFixtureAccountProjectionStore, defaults: UserDefaults, suite: String,
        baseline: PreservedState, sourceLocation: SourceLocation = #_sourceLocation,
        operation: () async throws -> Void
    ) async throws {
        do {
            try await operation()
            Issue.record("\(operationName) must refuse unsupported critical study.", sourceLocation: sourceLocation)
        } catch UITestFixtureAccountProjectionStore.StoreError.criticalStudyUnavailable {
            #expect(UITestFixtureAccountProjectionStore.StoreError.criticalStudyUnavailable.localizedDescription
                == unavailableReason, sourceLocation: sourceLocation)
        } catch {
            Issue.record("\(operationName) must throw criticalStudyUnavailable, received \(error).",
                         sourceLocation: sourceLocation)
        }
        let after = try await capture(store: store, defaults: defaults, suite: suite)
        expectPreserved(after, baseline: baseline, sourceLocation: sourceLocation)
    }

    private func expectPreserved(
        _ state: PreservedState, baseline: PreservedState,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        #expect(state.account == baseline.account, sourceLocation: sourceLocation)
        #expect(state.envelope == baseline.envelope, sourceLocation: sourceLocation)
        #expect(state.recovery == baseline.recovery, sourceLocation: sourceLocation)
        #expect(Set(state.domain.keys) == Set(baseline.domain.keys), sourceLocation: sourceLocation)
        #expect(NSDictionary(dictionary: state.domain).isEqual(NSDictionary(dictionary: baseline.domain)),
                sourceLocation: sourceLocation)
    }

    private func expectNoStudyEffects(
        _ container: UITestDashboardAppContainer, sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let isolation = container.isolation.snapshot()
        #expect(isolation.records.filter {
            [.lessonCompletion, .reviewSubmission].contains($0.kind)
        }.isEmpty, sourceLocation: sourceLocation)
        #expect(isolation.externalRequests.isEmpty, sourceLocation: sourceLocation)
    }
}
