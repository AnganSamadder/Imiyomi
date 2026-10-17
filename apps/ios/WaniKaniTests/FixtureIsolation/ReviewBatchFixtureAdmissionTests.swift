import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct ReviewBatchFixtureAdmissionTests {
    enum Probe: String, CaseIterable, Sendable {
        case legacyAuthentication, legacyScenario, singleRadical, unknown

        var arguments: [String] {
            switch self {
            case .legacyAuthentication: ["-UITestingAuthenticated"]
            case .legacyScenario: ["-UITestScenario", "activeMidLevel"]
            case .singleRadical: ["-FixtureReviewSingleRadical"]
            case .unknown: ["-FixtureUnknownReviewProbe"]
            }
        }
    }

    @Test
    func explicitResetAdmitsTwelveWholeReviewsWithoutChangingAnotherAccount() async throws {
        let runID = "review-batch-reset-\(UUID().uuidString)"
        let otherRunID = "review-batch-preserved-\(UUID().uuidString)"
        defer {
            RootAppRuntime.disposeFixtureState(runID: runID)
            RootAppRuntime.disposeFixtureState(runID: otherRunID)
        }
        let suite = "WaniKani.Fixtures.Account.\(runID)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        // The former reset-only launch left metadata without an admitted account.
        defaults.set(Data([255, 0, 17]), forKey: "preserved-probe-metadata")
        let otherSuites = try preservedSuites(runID: otherRunID)
        for name in otherSuites {
            try #require(UserDefaults(suiteName: name)).set(Data([17, 255]), forKey: "sentinel")
        }

        let container = try makeRoot(runID: runID, reset: true)
        try await expectCanonicalQueue(container)
        let projection = container.accountProjection
        let store = try #require(projection)
        let before = try await store.snapshot()
        #expect(defaults.object(forKey: "preserved-probe-metadata") == nil)
        let review = container.makeReviewsViewModel()
        await review.load()
        try #require(review.state == .ready)
        #expect(review.remainingQuestionCount == 24)
        try await completeOneReview(review, container: container)
        let confirmed = try await store.snapshot()
        try expectSingleConfirmation(before: before, after: confirmed)
        review.userAnswer = "retained draft"
        await review.persistVisibleSessionFromView()

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let restoredContainer = try makeRoot(runID: runID, reset: false)
        #expect(try await restoredContainer.accountProjection?.snapshot() == confirmed)
        let restored = restoredContainer.makeReviewsViewModel()
        await restored.load()
        #expect(restored.state == .ready)
        #expect(restored.userAnswer == "retained draft")
        #expect(restored.remainingQuestionCount == review.remainingQuestionCount)

        let resetAgain = try makeRoot(runID: runID, reset: true)
        try await expectCanonicalQueue(resetAgain)
        let fresh = resetAgain.makeReviewsViewModel()
        await fresh.load()
        #expect(fresh.remainingQuestionCount == 24)
        #expect(fresh.userAnswer.isEmpty)
        for name in otherSuites {
            #expect(UserDefaults(suiteName: name)?.data(forKey: "sentinel") == Data([17, 255]))
        }
    }

    @Test(arguments: Probe.allCases)
    func resetDoesNotAdmitDiagnosticSelectorsAsCanonical(_ probe: Probe) async throws {
        let runID = "review-batch-probe-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let container = try makeRoot(runID: runID, reset: true, extraArguments: probe.arguments)
        let queue = try await container.makeFixtureReviewSessionRepository().startReviewSession()
        let isCanonical = container.usesCanonicalCommonNamedAccount
        let hasProjection = container.accountProjection != nil
        #expect(!isCanonical)
        #expect(!hasProjection)
        #expect(queue.count == (probe == .singleRadical ? 1 : 12))
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
        #expect(container.isolation.snapshot().records.allSatisfy { $0.kind != .reviewSubmission })
    }

    @Test(arguments: [false, true])
    func directContainerCannotRepairPreservedState(resetFlag: Bool) throws {
        let runID = "review-batch-direct-refusal-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let suite = "WaniKani.Fixtures.Account.\(runID)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.set(Data([255, 0, 17]), forKey: "preserved-probe-metadata")
        let before = try #require(defaults.persistentDomain(forName: suite))
        let isolation = FixtureIsolationBoundary()
        do {
            _ = try UITestDashboardFixture.makeValidatedContainer(
                for: .activeMidLevel, fixtureScenario: .activeMidLevel,
                isolation: isolation, fixtureRunID: runID,
                arguments: ["-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                            "-FixtureAccountScenario", "activeMidLevel"]
                    + (resetFlag ? ["-FixtureResetPersistentState"] : []),
                audioAssetProvider: FixtureSilentAudioAssetWriter()
            )
            Issue.record("Only the root's explicit reset may dispose fixture state before admission.")
        } catch UITestFixtureAccountProjectionStore.StoreError.accountAdmissionUnavailable {
            // Container admission itself must still refuse before writing metadata.
        }
        let after = defaults.persistentDomain(forName: suite) ?? [:]
        #expect(NSDictionary(dictionary: after).isEqual(NSDictionary(dictionary: before)))
        #expect(isolation.snapshot().records.isEmpty)
        #expect(isolation.snapshot().externalRequests.isEmpty)
    }

    private func makeRoot(
        runID: String, reset: Bool, extraArguments: [String] = []
    ) throws -> UITestDashboardAppContainer {
        let arguments = ["-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                         "-FixtureAccountScenario", "activeMidLevel"]
            + (reset ? ["-FixtureResetPersistentState"] : []) + extraArguments
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
                           "WANIKANI_NETWORK_DENY_ALL": "1"]
        #expect(NetworkRequestPolicy.resolved(arguments: arguments, environment: environment) == .denyAll)
        let runtime = RootAppRuntime.make(
            arguments: arguments, environment: environment,
            makeProductionRuntime: { preconditionFailure("Review batch fixtures cannot construct production.") }
        )
        #expect(runtime.isFixture)
        return try #require(runtime.container as? UITestDashboardAppContainer)
    }

    private func expectCanonicalQueue(_ container: UITestDashboardAppContainer) async throws {
        let queue = try await container.makeFixtureReviewSessionRepository().startReviewSession()
        #expect(queue.count == 12)
        #expect(Set(queue.map(\.subjectID)).count == 12)
        #expect(queue.allSatisfy { $0.subjectType == .kanji })
        let projection = container.accountProjection
        let account = try await #require(projection).snapshot()
        #expect(queue.allSatisfy { assignment in
            account.subjects.contains { $0.id == assignment.subjectID && $0.hasReadings }
        })
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }

    private func completeOneReview(
        _ review: ReviewSessionViewModel, container: UITestDashboardAppContainer
    ) async throws {
        for _ in 0..<24 {
            let subject = try #require(review.currentSubject)
            let prompt = try #require(review.prompt)
            let answer = prompt.questionType == .meaning ? subject.primaryMeaning : subject.primaryReading
            review.userAnswer = try #require(answer)
            await review.submitCurrentAnswer()
            try #require(review.lastAnswerCorrect == true)
            await review.next()
            let remaining = try await container.makeFixtureReviewSessionRepository().startReviewSession()
            if remaining.count < 12 { return }
        }
        Issue.record("Correctly answering both sides must confirm at least one review.")
    }

    private func preservedSuites(runID: String) throws -> [String] {
        let scope = try FixtureAccountScope(runID: runID, accountID: "activeMidLevel")
        return ["WaniKani.Fixtures.Account.\(runID)", "WaniKani.Fixtures.Theme.\(runID)",
                "WaniKani.Fixtures.ScriptState.\(scope.storagePartition)"]
    }

    private func expectSingleConfirmation(
        before: HermeticFixtureAccountProjection, after: HermeticFixtureAccountProjection
    ) throws {
        #expect(after.reviews.count == before.reviews.count + 1)
        let added = after.reviews.filter { !before.reviews.contains($0) }
        try #require(added.count == 1)
        let accepted = try #require(added.first)
        let assignmentID = accepted.assignmentID
        let original = try #require(before.assignments.first { $0.id == assignmentID })
        let confirmed = try #require(after.assignments.first { $0.id == assignmentID })
        #expect(confirmed.srsStage == original.srsStage + 1)
        #expect(confirmed.availableAt != original.availableAt)
        #expect(accepted.subjectID == original.subjectID)
        #expect(accepted.startingSRSStage == original.srsStage)
        #expect(accepted.endingSRSStage == confirmed.srsStage)
        #expect(accepted.isCorrect)
    }
}
