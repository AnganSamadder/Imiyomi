import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct FixtureEmptyQueueAccountProjectionTests {
    @Test
    func test_emptyAccount_rootReaders_preserveReturningAccountAcrossRefreshAndRestoration() async throws {
        let runID = "empty-account-projection-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        var originalAccount: HermeticFixtureAccountProjection?
        var originalProfile: UITestFixtureStudyProfile?
        var originalProjectionBytes: Data?

        for reconstruction in 0...1 {
            if reconstruction == 1 {
                RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
            }
            let runtime = RootAppRuntime.make(
                arguments: [
                    "-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                    "-FixtureAccountScenario", FixtureAccountScenario.emptyQueues.rawValue
                ],
                environment: [
                    "WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
                    "WANIKANI_NETWORK_DENY_ALL": "1"
                ],
                makeProductionRuntime: {
                    preconditionFailure("Empty-account reader contracts must never construct production.")
                }
            )
            let container = try #require(runtime.container as? UITestDashboardAppContainer)
            // This is the intended baseline failure. Later assertions are not
            // exercised until ordinary empty accounts have shared admission.
            let projection = try #require(container.accountProjection)
            let profile = try #require(container.studyProfile)
            let account = try await projection.snapshot()
            let defaults = try #require(UserDefaults(suiteName: "WaniKani.Fixtures.Account.\(runID)"))
            // Compare opaque persisted bytes only; do not decode the private envelope.
            let projectionKey = "FixtureAccount.confirmedProjection.v1"
            let persisted = try #require(defaults.data(forKey: projectionKey))
            if reconstruction == 0 {
                originalAccount = account
                originalProfile = profile
                originalProjectionBytes = persisted
            } else {
                #expect(account == originalAccount)
                #expect(profile == originalProfile)
                #expect(persisted == originalProjectionBytes)
            }

            #expect(profile.accountKind == FixtureAccountScenario.emptyQueues.rawValue)
            #expect(profile.studyDate == container.clock.date)
            #expect(account.currentLevel == 4)
            #expect(account.assignments.count == 26)
            #expect(account.assignments.allSatisfy { $0.startedAt != nil })
            #expect(account.assignments.filter(\.isAvailableForLesson).isEmpty)
            #expect(account.reviews.count == 32)
            #expect(account.lastFullSyncDate == container.clock.date.addingTimeInterval(-300))
            let subjectsByID = Dictionary(uniqueKeysWithValues: account.subjects.map { ($0.id, $0) })
            let assignmentsByID = Dictionary(uniqueKeysWithValues: account.assignments.map { ($0.id, $0) })
            let assignedSubjectIDs = Set(account.assignments.map(\.subjectID))
            #expect(account.assignments.allSatisfy {
                subjectsByID[$0.subjectID]?.object == $0.subjectType.rawValue
            })
            #expect(account.reviews.allSatisfy {
                assignmentsByID[$0.assignmentID]?.subjectID == $0.subjectID
            })
            let unassigned = account.subjects.filter { !assignedSubjectIDs.contains($0.id) }
            try #require(unassigned.isEmpty == false)
            #expect(unassigned.allSatisfy { $0.catalogState == .locked })

            let visibleAssignments = account.assignments.filter { !$0.hidden }
            let eligibleDates = visibleAssignments.filter {
                $0.startedAt != nil && $0.burnedAt == nil && (1...8).contains($0.srsStage)
            }.compactMap(\.availableAt)
            try #require(eligibleDates.isEmpty == false)
            #expect(eligibleDates.allSatisfy { $0 > profile.studyDate })
            let expectedHours = Dictionary(grouping: eligibleDates.filter {
                $0 > profile.studyDate && $0 <= profile.studyDate.addingTimeInterval(86_400)
            }, by: { $0 }).mapValues(\.count)
            let today = container.makeDashboardViewModel()
            let progress = container.makeProgressOverviewViewModel()
            let calendar = progress.heatMapViewModel.calendar
            #expect(calendar.identifier == profile.calendar.identifier)
            #expect(calendar.timeZone == profile.calendar.timeZone)
            let reviewDays = Dictionary(grouping: account.reviews) {
                calendar.startOfDay(for: $0.createdAt)
            }.mapValues(\.count)
            let lessonDays = Dictionary(grouping: visibleAssignments.compactMap(\.startedAt)) {
                calendar.startOfDay(for: $0)
            }.mapValues(\.count)
            let activityDays = Set(reviewDays.keys).union(lessonDays.keys)

            for read in 0...1 {
                if read == 0 {
                    await today.load()
                    await progress.load()
                } else {
                    await today.refresh()
                    await progress.refresh()
                }
                try #require(today.state == .loaded)
                try #require(progress.state == .loaded)
                #expect(today.refreshErrorMessage == nil)
                #expect(progress.errorMessage == nil)
                let summaryForecast = try #require(today.forecast)
                let assignmentForecast = try #require(today.assignmentForecast)
                #expect(summaryForecast.availableLessonsCount == 0)
                #expect(summaryForecast.availableReviewsCount == 0)
                #expect(assignmentForecast.availableNowCount == 0)
                #expect(summaryForecast.nextReviewsAt == eligibleDates.min())
                #expect(Dictionary(uniqueKeysWithValues: summaryForecast.hourlyReviews.map {
                    ($0.availableAt, $0.incomingCount)
                }) == expectedHours)
                #expect(assignmentForecast.dailyReviews.count == 5)
                for day in assignmentForecast.dailyReviews {
                    let end = try #require(calendar.date(byAdding: .day, value: 1, to: day.day))
                    #expect(day.incomingCount == eligibleDates.filter {
                        $0 >= day.day && $0 < end
                    }.count)
                }

                let snapshot = try #require(progress.snapshot)
                #expect(snapshot.currentLevel == account.currentLevel)
                #expect(snapshot.subjects == account.subjects)
                #expect(snapshot.assignments == visibleAssignments)
                #expect(snapshot.lastSyncDate == account.lastFullSyncDate)
                #expect(snapshot.referenceDate == profile.studyDate)
                let categories: [(ProgressSRSCategory, ClosedRange<Int>)] = [
                    (.apprentice, 1...4), (.guru, 5...6), (.master, 7...7),
                    (.enlightened, 8...8), (.burned, 9...9)
                ]
                for (category, stages) in categories {
                    #expect(snapshot.srsCategories[category]?.total == visibleAssignments.filter {
                        stages.contains($0.srsStage)
                    }.count)
                }
                let levelRadicals = account.subjects.filter {
                    $0.level == account.currentLevel && $0.object == SubjectType.radical.rawValue
                }
                let passedIDs = Set(visibleAssignments.filter { $0.passedAt != nil }.map(\.subjectID))
                #expect(snapshot.currentLevelProgress.radicals.total == levelRadicals.count)
                #expect(snapshot.currentLevelProgress.radicals.completed == levelRadicals.filter {
                    passedIDs.contains($0.id)
                }.count)
                #expect(Set(snapshot.activityByDay.keys) == activityDays)
                for day in activityDays {
                    #expect(snapshot.activityByDay[day]?.reviews == (reviewDays[day] ?? 0))
                    #expect(snapshot.activityByDay[day]?.lessons == (lessonDays[day] ?? 0))
                }
                #expect(snapshot.daysStudied == activityDays.count)
                #expect(snapshot.periodSummaries[.allTime]?.completed == account.reviews.count)
                #expect(try await projection.snapshot() == account)
                #expect(defaults.data(forKey: projectionKey) == originalProjectionBytes)
            }

            let lessons = container.makeLessonsViewModel()
            await lessons.load()
            #expect(lessons.state == .empty)
            #expect(try await projection.snapshot() == account)
            #expect(defaults.data(forKey: projectionKey) == originalProjectionBytes)
            #expect(container.isolation.snapshot().records.filter {
                [.lessonCompletion, .reviewSubmission].contains($0.kind)
            }.isEmpty)
            #expect(container.isolation.snapshot().externalRequests.isEmpty)
        }
    }
}
