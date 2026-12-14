import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct FixtureActiveLessonAllowanceRestorationTests {
    @Test
    func test_activeLessonAllowance_confirmedStart_isCountedOnceAfterRootReconstruction() async throws {
        let runID = "active-allowance-restoration-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let arguments = [
            "-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", FixtureAccountScenario.activeMidLevel.rawValue
        ]
        let environment = [
            "WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
            "WANIKANI_NETWORK_DENY_ALL": "1"
        ]
        try #require(NetworkRequestPolicy.resolved(
            arguments: arguments, environment: environment
        ) == .denyAll)
        @MainActor
        func makeRuntime() -> RootAppRuntime {
            RootAppRuntime.make(
                arguments: arguments,
                environment: environment,
                makeProductionRuntime: {
                    preconditionFailure("Active allowance restoration must not construct production dependencies.")
                }
            )
        }

        let studyDate = Date(timeIntervalSince1970: 1_736_956_800)
        let historicalStart = studyDate.addingTimeInterval(-86_400)
        let defaults = try #require(UserDefaults(suiteName: "WaniKani.Fixtures.Account.\(runID)"))
        let firstRuntime = makeRuntime()
        let first = try #require(firstRuntime.container as? UITestDashboardAppContainer)
        let profile = try #require(first.studyProfile)
        try #require(profile.accountKind == "activeMidLevel")
        try #require(profile.studyDate == studyDate)
        try #require(first.clock.date == studyDate)
        try #require(profile.calendar.identifier == .gregorian)
        try #require(profile.calendar.timeZone == .gmt)
        let projection = try #require(first.accountProjection)
        let initialAccount = try await projection.snapshot()
        try #require(initialAccount.currentLevel == 4)
        try #require(initialAccount.assignments.count == 29)
        let historicalAssignments = initialAccount.assignments.filter {
            (10...35).contains($0.id)
        }.sorted { $0.id < $1.id }
        try #require(historicalAssignments.map(\.id) == Array(10...35))
        try #require(historicalAssignments.map(\.subjectID) == Array(10...35))
        try #require(historicalAssignments.allSatisfy { $0.startedAt == historicalStart })
        try #require(initialAccount.lastFullSyncDate == studyDate.addingTimeInterval(-300))
        try #require(defaults.data(forKey: "LessonSession.completedAssignments") == nil)
        try #require(defaults.data(forKey: "LessonSession.acceptedStarts.v1") == nil)

        let repository = first.makeFixtureLessonSessionRepository()
        let settings = await repository.fetchStudySettings()
        try #require(settings.maximumDailyLessons == 15)
        let initialAllowance = try await repository.fetchDailyLessonAllowance()
        try #require(initialAllowance == 15)
        let initialQueue = try await repository.fetchAvailableLessonQueue()
        try #require(initialQueue.map(\.assignmentID) == [42, 43, 44])
        try #require(initialQueue.map { $0.subject.id } == [100, 101, 102])
        let chosen = try #require(initialQueue.first { $0.assignmentID == 42 })
        try #require(chosen.subject.id == 100)
        try #require(chosen.subject.object == "radical")
        try #require(chosen.subject.primaryMeaning == "Ground")
        let initialLesson = try #require(initialAccount.assignments.first { $0.id == 42 })
        try #require(initialLesson.srsStage == 0 && initialLesson.startedAt == nil)
        try #require(initialLesson.unlockedAt == studyDate)
        try #require(first.isolation.snapshot().records.isEmpty)
        try #require(first.isolation.snapshot().externalRequests.isEmpty)

        try await repository.completeLesson(assignmentID: 42, startedAt: studyDate)
        let allowanceAfterAcceptance = try await repository.fetchDailyLessonAllowance()
        #expect(allowanceAfterAcceptance == 14)
        let confirmedAccount = try await projection.snapshot()
        let expectedConfirmed = AssignmentSnapshot(
            id: 42, subjectID: 100, subjectType: .radical, srsStage: 1,
            availableAt: nil, unlockedAt: studyDate, startedAt: studyDate,
            passedAt: nil, burnedAt: nil, hidden: false
        )
        #expect(confirmedAccount.assignments.first { $0.id == 42 } == expectedConfirmed)
        #expect(confirmedAccount.subjects.first { $0.id == 100 }?.catalogState == .inReviews)
        #expect(confirmedAccount.reviews == initialAccount.reviews)
        #expect(confirmedAccount.lastFullSyncDate == initialAccount.lastFullSyncDate)
        #expect(confirmedAccount.assignments.filter { $0.id != 42 }
            == initialAccount.assignments.filter { $0.id != 42 })
        // Treat stored receipts as opaque bytes; do not decode or repair their format.
        let completedReceipt = try #require(defaults.data(forKey: "LessonSession.completedAssignments"))
        let acceptedStartReceipt = try #require(defaults.data(forKey: "LessonSession.acceptedStarts.v1"))

        for reconstruction in 0...1 {
            let container: UITestDashboardAppContainer
            if reconstruction == 0 {
                container = first
            } else {
                RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
                let restoredRuntime = makeRuntime()
                container = try #require(restoredRuntime.container as? UITestDashboardAppContainer)
            }
            #expect(container.studyProfile == profile)
            #expect(container.clock.date == studyDate)
            let store = try #require(container.accountProjection)
            let restoredAccount = try await store.snapshot()
            #expect(restoredAccount == confirmedAccount)
            #expect(restoredAccount.assignments.filter { (10...35).contains($0.id) }
                .sorted { $0.id < $1.id } == historicalAssignments)

            let reader = container.makeFixtureLessonSessionRepository()
            for _ in 0...1 {
                let allowance = try await reader.fetchDailyLessonAllowance()
                #expect(allowance == 14, "The accepted Ground start must consume exactly one daily slot.")
                let queue = try await reader.fetchAvailableLessonQueue()
                #expect(queue.map(\.assignmentID) == [43, 44])
                #expect(queue.map { $0.subject.id } == [101, 102])
            }
            let today = container.makeDashboardViewModel()
            await today.load()
            await today.refresh()
            #expect(today.state == .loaded)
            #expect(today.forecast?.availableLessonsCount == 2)
            let progress = container.makeProgressOverviewViewModel()
            await progress.load()
            await progress.refresh()
            try #require(progress.state == .loaded)
            let snapshot = try #require(progress.snapshot)
            #expect(snapshot.assignments == confirmedAccount.assignments)
            #expect(snapshot.lastSyncDate == initialAccount.lastFullSyncDate)
            #expect(snapshot.activityByDay[profile.calendar.startOfDay(for: studyDate)]?.lessons == 1)
            // Equal timestamps represent 26 distinct historical starts, not one event.
            #expect(snapshot.activityByDay[profile.calendar.startOfDay(for: historicalStart)]?.lessons == 26)
            let afterReads = try await store.snapshot()
            #expect(afterReads == confirmedAccount)
            #expect(defaults.data(forKey: "LessonSession.completedAssignments") == completedReceipt)
            #expect(defaults.data(forKey: "LessonSession.acceptedStarts.v1") == acceptedStartReceipt)
            let audit = container.isolation.snapshot()
            if reconstruction == 0 {
                #expect(audit.records.count == 1)
                #expect(audit.records.map(\.kind) == [.lessonCompletion])
                #expect(audit.records.map(\.targetID) == ["42"])
                #expect(audit.records.map(\.result) == [.succeeded])
            } else {
                #expect(audit.records.isEmpty)
            }
            #expect(audit.externalRequests.isEmpty)
        }
    }
}
