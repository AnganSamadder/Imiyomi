import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct FixtureStudyMaterialReaderTests {
    @Test
    func test_groundStudyMaterial_ordinaryAccount_readersShareDefault() async throws {
        let runID = "ground-material-default-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let container = try makeContainer(runID: runID)
        let (lessonMaterial, detailMaterial) = try await readGroundMaterial(container)

        #expect(lessonMaterial.meaningNote == "Picture the ground beneath the line.")
        #expect(lessonMaterial.readingNote == nil)
        #expect(lessonMaterial.meaningSynonyms == ["Floor"])
        #expect(detailMaterial.meaningNote == lessonMaterial.meaningNote)
        #expect(detailMaterial.readingNote == lessonMaterial.readingNote)
        #expect(detailMaterial.meaningSynonyms == lessonMaterial.meaningSynonyms)
        #expect(container.isolation.snapshot().records.allSatisfy { $0.kind == .lessonSessionSave })
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test
    func test_groundStudyMaterial_acceptedEmpty_remainsEmptyAcrossReadersAndRelaunch() async throws {
        let runID = "ground-material-empty-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let container = try makeContainer(runID: runID)
        let projection = try #require(container.accountProjection)
        let originalAccount = try await projection.snapshot()
        let detail = container.makeSubjectDetailViewModel(subjectID: 100)
        await detail.load()
        try #require(detail.state == .loaded)
        try #require(detail.subject?.id == 100)

        // Use the actual root's journaled writer, not a direct defaults seed.
        await detail.saveStudyMaterial(meaningNote: nil, readingNote: nil, meaningSynonyms: [])
        guard case .succeeded(let attempt) = detail.studyMaterialMutationState else {
            Issue.record("The empty override must be accepted by the root's journaled fixture writer.")
            return
        }
        #expect(attempt.payload.subjectID == 100)
        #expect(attempt.payload.meaningNote == nil)
        #expect(attempt.payload.readingNote == nil)
        #expect(attempt.payload.meaningSynonyms.isEmpty)
        let accepted = try #require(
            try await container.makeFixtureSubjectStudyMaterialRepository().acceptedResult(subjectID: 100)
        )
        #expect(accepted.payload == attempt.payload)
        #expect(detail.studyMaterial == accepted.snapshot)

        let (freshLesson, freshDetail) = try await readGroundMaterial(container)
        #expect(freshLesson == accepted.snapshot)
        #expect(freshDetail == accepted.snapshot)
        #expect(try await projection.snapshot() == originalAccount)
        let records = container.isolation.snapshot().records
        #expect(records.allSatisfy { $0.kind == .lessonSessionSave || $0.kind == .studyMaterialUpdate })
        let materialWrites = records.filter { $0.kind == .studyMaterialUpdate }
        try #require(materialWrites.count == 1)
        #expect(materialWrites[0].targetID == "100")
        #expect(materialWrites[0].payload["operationID"] == attempt.id)
        #expect(materialWrites[0].result == .succeeded)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)

        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let reconstructed = try makeContainer(runID: runID)
        let restoredAccepted = try #require(
            try await reconstructed.makeFixtureSubjectStudyMaterialRepository().acceptedResult(subjectID: 100)
        )
        #expect(restoredAccepted == accepted)
        let (restoredLesson, restoredDetail) = try await readGroundMaterial(reconstructed)
        #expect(restoredLesson == accepted.snapshot)
        #expect(restoredDetail == accepted.snapshot)
        let restoredProjection = try #require(reconstructed.accountProjection)
        #expect(try await restoredProjection.snapshot() == originalAccount)
        #expect(reconstructed.isolation.snapshot().records.allSatisfy { $0.kind == .lessonSessionSave })
        #expect(reconstructed.isolation.snapshot().externalRequests.isEmpty)
    }

    private func readGroundMaterial(
        _ container: UITestDashboardAppContainer
    ) async throws -> (StudyMaterialSnapshot, StudyMaterialSnapshot) {
        let lessons = container.makeLessonsViewModel()
        let detail = container.makeSubjectDetailViewModel(subjectID: 100)
        await lessons.load()
        await detail.load()
        try #require(lessons.state == .studying)
        try #require(lessons.currentSubject?.id == 100)
        try #require(detail.state == .loaded)
        try #require(detail.subject?.id == 100)
        #expect(lessons.studyMaterialError == nil)
        #expect(detail.studyMaterialError == nil)
        let lessonMaterial = try #require(lessons.studyMaterial)
        let detailMaterial = try #require(detail.studyMaterial)
        #expect(lessonMaterial.subjectID == 100)
        #expect(detailMaterial.subjectID == 100)
        return (lessonMaterial, detailMaterial)
    }

    private func makeContainer(runID: String) throws -> UITestDashboardAppContainer {
        let runtime = RootAppRuntime.make(
            arguments: ["-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                        "-FixtureAccountScenario", "activeMidLevel"],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
                          "WANIKANI_NETWORK_DENY_ALL": "1"],
            makeProductionRuntime: {
                preconditionFailure("Study Material reader contracts must not construct production dependencies.")
            }
        )
        return try #require(runtime.container as? UITestDashboardAppContainer)
    }
}

@MainActor
struct ReviewDefinitionFixtureIsolationTests {
    @Test(arguments: [false, true])
    func relatedDefinitionsUseIsolatedMaterialAndEnrichmentWithoutMutatingReview(inFeedback: Bool) async throws {
        let runID = "review-definition-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let container = try makeNavigationContainer(runID: runID)
        let review = container.makeReviewsViewModel()
        await review.load()
        try #require(review.state == .ready)
        let prompt = try #require(review.prompt)
        review.userAnswer = prompt.questionType == .meaning ? "unrelated" : "ほか"
        if inFeedback { await review.submitCurrentAnswer() }
        await review.persistVisibleSessionFromView()
        let originalPhase = review.phase
        let originalAnswer = review.userAnswer
        let originalCount = review.remainingQuestionCount
        let originalResult = review.lastAnswerCorrect
        let details = SubjectDetailsViewModel(subject: try #require(review.currentSubject), reviewViewModel: review)
        await details.load()
        #expect(details.relatedComponents.map(\.id) == [302, 303])
        let first = container.makeSubjectDetailViewModel(subjectID: 301)
        let second = container.makeSubjectDetailViewModel(subjectID: 301)
        await first.load(includesAdjacentSubjects: false)
        await second.load(includesAdjacentSubjects: false)
        let baseline = SubjectStudyMaterialEditBaseline(material: first.studyMaterial)
        await second.saveStudyMaterial(
            meaningNote: "Saved in nested page", readingNote: second.studyMaterial?.readingNote,
            meaningSynonyms: second.studyMaterial?.meaningSynonyms ?? []
        )
        await first.saveStudyMaterial(
            meaningNote: baseline.meaningNote, readingNote: baseline.readingNote,
            meaningSynonyms: ["Private room"], baseline: baseline
        )
        await details.load()
        #expect(details.studyMaterial?.meaningNote == "Saved in nested page")
        #expect(details.studyMaterial?.readingNote == "Say へや aloud.")
        #expect(details.studyMaterial?.meaningSynonyms == ["Private room"])
        #expect(review.prompt == prompt)
        #expect(review.phase == originalPhase)
        #expect(review.userAnswer == originalAnswer)
        #expect(review.lastAnswerCorrect == originalResult)
        #expect(review.remainingQuestionCount == originalCount)
        await assertHermeticEnrichment(container, subject: try #require(second.subject))
        assertHermeticRecorder(container)
        if inFeedback {
            await assertUndoResetsInput(review)
        } else {
            try await assertPersistedDraft(container, answer: originalAnswer)
        }
    }

    @Test(arguments: [false, true])
    func reviewSubjectNavigationOptInUsesRichLocalCatalogWithoutChangingQueue(navigationEnabled: Bool) async throws {
        let runID = "review-navigation-wiring-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let container = try makeNavigationContainer(runID: runID, navigationEnabled: navigationEnabled)
        let review = container.makeReviewsViewModel()
        await review.load()
        try #require(review.state == .ready)
        let subject = try #require(review.currentSubject)
        #expect(subject.id == 301)
        #expect(subject.characters == "部屋")
        #expect(subject.primaryMeaning == "Room")
        #expect(subject.componentSubjectIDs == (navigationEnabled ? [302, 303] : []))
        let details = SubjectDetailsViewModel(subject: subject, reviewViewModel: review)
        await details.load()
        #expect(details.relatedComponents.map(\.id) == (navigationEnabled ? [302, 303] : []))
        let queue = try await container.makeFixtureReviewSessionRepository().startReviewSession()
        #expect(queue.map(\.id) == [52])
        #expect(queue.map(\.subjectID) == [301])
        #expect(container.isolation.snapshot().records.allSatisfy { $0.kind != .reviewSubmission })
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }

    private func makeNavigationContainer(
        runID: String, navigationEnabled: Bool = true
    ) throws -> UITestDashboardAppContainer {
        let runtime = RootAppRuntime.make(
            arguments: ["-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                        "-UITestScenario", "reviewVocabulary"]
                + (navigationEnabled ? ["-FixtureReviewSubjectNavigation"] : []),
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
                          "WANIKANI_NETWORK_DENY_ALL": "1"],
            makeProductionRuntime: { preconditionFailure("Review definitions require isolated dependencies.") }
        )
        return try #require(runtime.container as? UITestDashboardAppContainer)
    }

    private func assertPersistedDraft(_ container: UITestDashboardAppContainer, answer: String) async throws {
        let snapshot = try #require(
            try await container.makeFixtureReviewSessionRepository().persistedReviewSessionForTesting()
        )
        #expect(snapshot.userAnswer == answer)
    }

    private func assertUndoResetsInput(_ review: ReviewSessionViewModel) async {
        await review.undo()
        #expect(review.phase == .answering)
        #expect(review.userAnswer.isEmpty)
        #expect(review.lastAnswerCorrect == nil)
    }

    private func assertHermeticRecorder(_ container: UITestDashboardAppContainer) {
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
        #expect(container.isolation.snapshot().events.contains { $0.kind == .linguisticEnrichmentDenied })
        #expect(container.isolation.snapshot().records.filter { $0.kind == .studyMaterialUpdate }.count == 2)
    }

    private func assertHermeticEnrichment(
        _ container: UITestDashboardAppContainer, subject: SubjectSnapshot
    ) async {
        let presentation = container.makeReviewPresentationDependencies()
        let enriched = await presentation.enrichmentProvider.enrich(subject: subject)
        #expect(enriched.pitchPatterns.isEmpty)
        #expect(enriched.strokeOrderSVG == nil)
    }
}
