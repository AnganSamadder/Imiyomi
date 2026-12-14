import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct FixtureCriticalAccountCoherenceTests {
    @Test("Critical Room statistics and assignment agree across actual root readers without refresh mutations")
    func criticalAccountSurvivesRefreshAndRootReconstruction() async throws {
        let runID = "critical-account-coherence-\(UUID().uuidString)"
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
        var originalAccount: HermeticFixtureAccountProjection?
        var originalProfile: UITestFixtureStudyProfile?
        var originalProgress: ProgressSnapshot?
        var originalToday: DashboardProgressSnapshot?

        for reconstruction in 0...1 {
            if reconstruction == 1 {
                RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
            }
            let runtime = RootAppRuntime.make(
                arguments: arguments,
                environment: environment,
                makeProductionRuntime: {
                    preconditionFailure("Critical account coherence must never construct production dependencies.")
                }
            )
            let container = try #require(runtime.container as? UITestDashboardAppContainer)
            #expect(container.accountProjection != nil)
            #expect(container.studyProfile != nil)
            let account = try await container.accountProjection?.snapshot()
            if let profile = container.studyProfile {
                #expect(profile.accountKind == FixtureAccountScenario.criticalItems.rawValue)
                #expect(profile.studyDate == container.clock.date)
                #expect(profile.calendar.identifier == .gregorian)
                #expect(profile.calendar.timeZone == .gmt)
            }
            if reconstruction == 0 {
                originalAccount = account
                originalProfile = container.studyProfile
            } else {
                #expect(account == originalAccount)
                #expect(container.studyProfile == originalProfile)
            }

            // Declared synthetic lifetime counters, not derived from retained events.
            let expectedStatistic = ReviewStatisticData(
                createdAt: container.clock.date.addingTimeInterval(-30 * 86_400),
                subjectID: 301, subjectType: .vocabulary,
                meaningCorrect: 21, meaningIncorrect: 29,
                meaningMaxStreak: 5, meaningCurrentStreak: 3,
                readingCorrect: 21, readingIncorrect: 29,
                readingMaxStreak: 4, readingCurrentStreak: 2,
                percentageCorrect: 42, hidden: false
            )
            let today = container.makeDashboardViewModel()
            let progress = container.makeProgressOverviewViewModel()
            let detail = container.makeSubjectDetailViewModel(subjectID: 301)

            for read in 0...1 {
                if read == 0 {
                    await today.load()
                    await progress.load()
                    await detail.load()
                } else {
                    await today.refresh()
                    await progress.refresh()
                    await detail.retryStatistics()
                    await detail.retryProgress()
                }
                try #require(today.state == .loaded)
                try #require(progress.state == .loaded)
                try #require(detail.state == .loaded)
                #expect(today.refreshErrorMessage == nil)
                #expect(progress.errorMessage == nil)
                #expect(detail.statisticsError == nil)
                #expect(detail.progressError == nil)
                let progressSnapshot = try #require(progress.snapshot)
                let todaySnapshot = try #require(today.progress)
                #expect(detail.reviewStatistic == expectedStatistic)
                #expect(detail.reviewStatistic?.meaningPercentageCorrect == 42)
                #expect(detail.reviewStatistic?.readingPercentageCorrect == 42)
                #expect(progressSnapshot.criticalItems.map(\.id) == [301])
                let critical = progressSnapshot.criticalItems.first { $0.id == 301 }
                #expect(critical?.subject.object == expectedStatistic.subjectType.rawValue)
                #expect(critical?.percentageCorrect == expectedStatistic.percentageCorrect)
                #expect(critical?.percentageCorrect == detail.reviewStatistic?.percentageCorrect)

                let assignment = progressSnapshot.assignments.first { $0.subjectID == 301 }
                #expect(assignment?.id == 2301)
                #expect(assignment?.subjectType == .vocabulary)
                #expect(assignment?.srsStage == 2)
                #expect(detail.assignment == assignment)
                #expect(container.dashboardAssignments.first { $0.subjectID == 301 } == assignment)
                #expect(account?.assignments.first { $0.subjectID == 301 } == assignment)
                #expect(todaySnapshot.srsStageCounts == SRSStageCounts(
                    apprentice: progressSnapshot.srsCategories[.apprentice]?.total ?? 0,
                    guru: progressSnapshot.srsCategories[.guru]?.total ?? 0,
                    master: progressSnapshot.srsCategories[.master]?.total ?? 0,
                    enlightened: progressSnapshot.srsCategories[.enlightened]?.total ?? 0,
                    burned: progressSnapshot.srsCategories[.burned]?.total ?? 0
                ))
                #expect(try await container.accountProjection?.snapshot() == account)
                if let account {
                    #expect(progressSnapshot.assignments == account.assignments)
                    #expect(progressSnapshot.lastSyncDate == account.lastFullSyncDate)
                }
                if reconstruction == 0 && read == 0 {
                    originalProgress = progressSnapshot
                    originalToday = todaySnapshot
                } else {
                    #expect(progressSnapshot == originalProgress)
                    #expect(todaySnapshot == originalToday)
                }
            }

            let accountMutationKinds: Set<FixtureMutationKind> = [
                .authenticationLogin, .authenticationLogout, .settingsSave,
                .lessonCompletion, .reviewSubmission, .studyMaterialUpdate,
                .assignmentResurrection, .communityCreateTopic, .communityReply,
                .communityEdit, .communityLike, .communityBookmark
            ]
            #expect(container.isolation.snapshot().records.filter {
                accountMutationKinds.contains($0.kind)
            }.isEmpty)
            #expect(container.isolation.snapshot().externalRequests.isEmpty)
        }
    }
}
