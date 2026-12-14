import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct FixtureLessonMaterialRouteEntryTests {
    @Test("Returning to an existing Lesson reads material saved in Detail without restarting study",
          arguments: [false, true])
    func detailClearRefreshesExistingLessonOnRouteEntry(quizzing: Bool) async throws {
        let runID = "lesson-material-route-entry-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let runtime = RootAppRuntime.make(
            arguments: ["-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                        "-FixtureAccountScenario", "activeMidLevel"],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
                          "WANIKANI_NETWORK_DENY_ALL": "1"],
            makeProductionRuntime: {
                preconditionFailure("Lesson route-entry contracts must use fixture dependencies only.")
            }
        )
        let container = try #require(runtime.container as? UITestDashboardAppContainer)
        let projection = try #require(container.accountProjection)
        let lessons = container.makeLessonsViewModel()
        await lessons.load()
        try #require(lessons.state == .studying)
        try #require(lessons.currentSubject?.id == 100)
        try #require(lessons.studyMaterial?.meaningSynonyms == ["Floor"])
        if quizzing {
            await lessons.loadLessonPicker()
            lessons.toggleLessonSelection(42)
            try #require(await lessons.startPickedLessons())
            try #require(await lessons.startQuiz() == .beganQuiz)
            lessons.userAnswer = "retained meaning draft"
            await lessons.persistDraftAnswer()
        }
        let originalState = lessons.state
        let originalSubject = lessons.currentSubject
        let originalProgress = lessons.quizProgressText
        let originalDraft = lessons.userAnswer
        let originalSession = await container.makeFixtureLessonSessionRepository().fetchLessonSession()
        let originalAccount = try await projection.snapshot()
        let originalScope = try #require(container.subjectNavigationAccountScope())

        let detail = container.makeSubjectDetailViewModel(subjectID: 100)
        await detail.load()
        try #require(detail.state == .loaded)
        await detail.saveStudyMaterial(meaningNote: nil, readingNote: nil, meaningSynonyms: [])
        guard case .succeeded(let attempt) = detail.studyMaterialMutationState else {
            Issue.record("The actual Detail writer must accept one empty material override.")
            return
        }
        let accepted = try #require(
            try await container.makeFixtureSubjectStudyMaterialRepository().acceptedResult(subjectID: 100)
        )
        #expect(accepted.payload == attempt.payload)
        #expect(accepted.snapshot.meaningNote == nil)
        #expect(accepted.snapshot.readingNote == nil)
        #expect(accepted.snapshot.meaningSynonyms.isEmpty)
        let recordsBeforeReturn = container.isolation.snapshot().records

        // Keep the same engine. No new VM, subject navigation, full reload or relaunch.
        await lessons.loadWhenPresented()

        #expect(lessons.studyMaterial == accepted.snapshot)
        #expect(lessons.studyMaterialError == nil)
        #expect(lessons.state == originalState)
        #expect(lessons.currentSubject == originalSubject)
        #expect(lessons.quizProgressText == originalProgress)
        #expect(lessons.userAnswer == originalDraft)
        let retainedSession = await container.makeFixtureLessonSessionRepository().fetchLessonSession()
        #expect(retainedSession == originalSession)
        #expect(try await projection.snapshot() == originalAccount)
        #expect(container.subjectNavigationAccountScope() == originalScope)
        let audit = container.isolation.snapshot()
        #expect(audit.records == recordsBeforeReturn)
        let materialWrites = audit.records.filter { $0.kind == .studyMaterialUpdate }
        try #require(materialWrites.count == 1)
        #expect(materialWrites[0].targetID == "100")
        #expect(materialWrites[0].payload["operationID"] == attempt.id)
        #expect(materialWrites[0].result == .succeeded)
        #expect(audit.externalRequests.isEmpty)
    }
}
