import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct CanonicalActiveAccountAdmissionTests {
    @Test
    func reviewPreviewMixedCompletesRandomizedQueueAndRestoresWithoutProduction() async throws {
        let runID = "review-preview-mixed-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let arguments = ["-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                         "-FixtureAccountScenario", "reviewPreviewMixed"]
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
                           "WANIKANI_NETWORK_DENY_ALL": "1"]
        try #require(NetworkRequestPolicy.resolved(arguments: arguments, environment: environment) == .denyAll)
        var productionConstructionCount = 0
        func makeRoot() -> RootAppRuntime {
            RootAppRuntime.make(arguments: arguments, environment: environment, makeProductionRuntime: {
                productionConstructionCount += 1
                preconditionFailure("The mixed review preview must never construct production dependencies.")
            })
        }
        let runtime = makeRoot()
        try #require(runtime.isFixture)
        let container = try #require(runtime.container as? UITestDashboardAppContainer)
        let store = try #require(container.accountProjection)
        let before = try await store.snapshot()
        try #require(container.studyProfile?.accountKind == "reviewPreviewMixed")
        #expect(before.currentLevel == 1)
        #expect(before.subjects.map(\.id) == [950001, 950002, 950003])
        #expect(before.assignments.map(\.subjectType) == [.radical, .kanji, .vocabulary])
        #expect(before.assignments.allSatisfy { $0.srsStage == 1 })
        #expect(before.reviews.isEmpty)
        let (today, progress) = try await loadInitialReaders(runtime: runtime, container: container)
        let model = container.makeReviewsViewModel()
        await model.load()
        try #require(model.state == .ready)
        #expect(model.remainingQuestionCount == 5)
        try await completeMixedReviews(model)
        #expect(model.state == .complete)
        #expect(model.attemptHistory.count == 5)
        let after = try await store.snapshot()
        await expectConfirmedReaders(
            container: container, before: before, after: after, today: today, progress: progress
        )

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let restored = try #require(makeRoot().container as? UITestDashboardAppContainer)
        #expect(try await restored.accountProjection?.snapshot() == after)
        let restoredToday = restored.makeDashboardViewModel()
        await restoredToday.load()
        #expect(restoredToday.forecast?.availableReviewsCount == 0)
        #expect(restoredToday.progress?.reviewsCompletedToday == 3)
        let accepted = await restored.makeFixtureReviewSessionRepository().acceptedReviewAssignmentIDs()
        #expect(accepted == Set(before.assignments.map(\.id)))
        #expect(productionConstructionCount == 0)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
        #expect(restored.isolation.snapshot().externalRequests.isEmpty)

        try expectForeignProfileRefusal(runID: runID)
    }

    @Test(arguments: [
        "-UITestLessonRelationshipParity", "-UITestLessonRelationshipPartial",
        "-UITestLessonRelationshipFailure", "-UITestLessonRelationshipLoading"
    ])
    func legacyRelationshipProbeRetainsItsDedicatedSeed(selector: String) async throws {
        let runID = "active-legacy-relationship-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let container = try UITestDashboardFixture.makeValidatedContainer(
            for: .activeMidLevel, fixtureScenario: .activeMidLevel,
            fixtureRunID: runID,
            arguments: ["-FixtureAccount", "-FixtureAccountAuthenticated", selector],
            audioAssetProvider: FixtureSilentAudioAssetWriter()
        )
        #expect(container.accountProjection == nil)
        #expect(container.lessonRelatedSubjects.contains { $0.id == 308 })
        #expect(container.browserSubjects.count == 18)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }

    private func completeMixedReviews(_ model: ReviewSessionViewModel) async throws {
        let expectedPrompts: Set<String> = [
            "radical-Meaning", "kanji-Meaning", "kanji-Reading", "vocabulary-Meaning", "vocabulary-Reading"
        ]
        var servedPrompts: Set<String> = []
        for _ in 0..<expectedPrompts.count {
            let prompt = try #require(model.prompt)
            let subject = try #require(model.currentSubject)
            let key = "\(prompt.subjectType)-\(prompt.questionType.rawValue)"
            #expect(expectedPrompts.contains(key))
            #expect(servedPrompts.insert(key).inserted)
            #expect(subject.object == prompt.subjectType)
            let answer = prompt.questionType == .meaning ? subject.primaryMeaning : subject.primaryReading
            model.userAnswer = try #require(answer)
            await model.submitCurrentAnswer()
            try #require(model.phase == .feedback)
            #expect(model.lastAnswerCorrect == true)
            await model.next()
        }
        #expect(servedPrompts == expectedPrompts)
    }

    private func loadInitialReaders(
        runtime: RootAppRuntime, container: UITestDashboardAppContainer
    ) async throws -> (DashboardHomeViewModel, ProgressOverviewViewModel) {
        try await runtime.bootstrapper.bootstrap(apiToken: "fixture-bootstrap", progress: { _ in })
        let today = container.makeDashboardViewModel()
        await today.load()
        #expect(today.forecast?.availableLessonsCount == 0)
        #expect(today.forecast?.availableReviewsCount == 3)
        #expect(today.progress?.srsStageCounts == SRSStageCounts(
            apprentice: 3, guru: 0, master: 0, enlightened: 0, burned: 0
        ))
        #expect(today.progress?.reviewsCompletedToday == 0)
        let progress = container.makeProgressOverviewViewModel()
        await progress.load()
        #expect(progress.snapshot?.periodSummaries[.allTime]?.completed == 0)
        #expect(progress.snapshot?.hasReviewStatisticHistory == false)
        return (today, progress)
    }

    private func expectForeignProfileRefusal(runID: String) throws {
        // A foreign profile cannot reinterpret or replace this durable account.
        let suite = "WaniKani.Fixtures.Account.\(runID)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let preserved = try #require(defaults.persistentDomain(forName: suite))
        do {
            _ = try UITestDashboardFixture.makeValidatedContainer(
                for: .activeMidLevel, fixtureScenario: .activeMidLevel,
                fixtureRunID: runID,
                arguments: ["-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated"],
                audioAssetProvider: FixtureSilentAudioAssetWriter()
            )
            Issue.record("An ordinary active account must not replace the mixed preview profile.")
        } catch UITestFixtureAccountProjectionStore.StoreError.studyProfileMismatch {
            // Expected before fixture metadata or account writes.
        }
        #expect(NSDictionary(dictionary: defaults.persistentDomain(forName: suite) ?? [:])
            .isEqual(NSDictionary(dictionary: preserved)))
    }

    private func expectConfirmedReaders(
        container: UITestDashboardAppContainer, before: HermeticFixtureAccountProjection,
        after: HermeticFixtureAccountProjection, today: DashboardHomeViewModel,
        progress: ProgressOverviewViewModel
    ) async {
        #expect(after.reviews.count == 3)
        #expect(Set(after.reviews.map(\.assignmentID)) == Set(before.assignments.map(\.id)))
        #expect(after.assignments.allSatisfy { $0.srsStage == 2 })
        await today.refresh()
        await progress.refresh()
        #expect(today.forecast?.availableLessonsCount == 0)
        #expect(today.forecast?.availableReviewsCount == 0)
        #expect(today.progress?.reviewsCompletedToday == 3)
        #expect(progress.snapshot?.periodSummaries[.allTime]?.completed == 3)
        #expect(progress.snapshot?.assignments == after.assignments)
        #expect(container.isolation.snapshot().records.filter {
            $0.kind == .reviewSubmission && $0.result == .succeeded
        }.count == 3)

    }

}
