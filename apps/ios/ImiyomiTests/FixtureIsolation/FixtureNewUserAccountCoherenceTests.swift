import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct FixtureNewUserAccountCoherenceTests {
    @Test
    func test_newUser_legacyNamespace_refusesAdmissionWithoutRewritingData() throws {
        let runID = "new-user-legacy-admission-\(UUID().uuidString)"
        let suite = "WaniKani.Fixtures.Account.\(runID)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let preserved: [String: Any] = [
            "scenario": FixtureAccountScenario.newUser.rawValue,
            "LessonSession.seedDayAnchor": Date(timeIntervalSince1970: 1_736_956_800),
            "legacy-sentinel": Data([0x01, 0x7F, 0x00])
        ]
        defaults.setPersistentDomain(preserved, forName: suite)
        let isolation = FixtureIsolationBoundary()
        do {
            _ = try UITestDashboardFixture.makeValidatedContainer(
                for: .newFreeUser, fixtureScenario: .newUser,
                isolation: isolation, fixtureRunID: runID,
                arguments: [
                    "-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                    "-FixtureAccountScenario", FixtureAccountScenario.newUser.rawValue
                ],
                audioAssetProvider: FixtureSilentAudioAssetWriter()
            )
            Issue.record("Legacy new-user namespace must refuse admission.")
        } catch UITestFixtureAccountProjectionStore.StoreError.accountAdmissionUnavailable {
            // Expected: old metadata is not evidence of versioned account admission.
        } catch {
            Issue.record("Unexpected admission error: \(error)")
        }
        #expect(NSDictionary(dictionary: defaults.persistentDomain(forName: suite) ?? [:])
            .isEqual(NSDictionary(dictionary: preserved)))
        #expect(isolation.snapshot().externalRequests.isEmpty)
        #expect(isolation.snapshot().records.isEmpty)
    }

    @Test
    func test_newUser_noWorkFixture_readersShareAccountThroughRefreshAndRestoration() async throws {
        let runID = "new-user-account-coherence-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        var originalAccount: HermeticFixtureAccountProjection?
        var originalProfile: UITestFixtureStudyProfile?
        var originalProgress: ProgressSnapshot?

        for reconstruction in 0...1 {
            if reconstruction == 1 {
                RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
            }
            let runtime = RootAppRuntime.make(
                arguments: [
                    "-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                    "-FixtureAccountScenario", FixtureAccountScenario.newUser.rawValue
                ],
                environment: [
                    "WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
                    "WANIKANI_NETWORK_DENY_ALL": "1"
                ],
                makeProductionRuntime: {
                    preconditionFailure("New-user coherence must never construct production dependencies.")
                }
            )
            let container = try #require(runtime.container as? UITestDashboardAppContainer)
            // Missing admission is a failure, but independent reader checks below
            // remain reachable on the existing legacy no-work composition.
            #expect(container.accountProjection != nil)
            #expect(container.studyProfile != nil)
            let account = try await container.accountProjection?.snapshot()
            if let account {
                #expect(account.currentLevel == 1)
                #expect(account.subjects.isEmpty)
                #expect(account.assignments.isEmpty)
                #expect(account.reviews.isEmpty)
                #expect(account.lastFullSyncDate == nil)
            }
            if let profile = container.studyProfile {
                #expect(profile.accountKind == FixtureAccountScenario.newUser.rawValue)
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
            #expect(container.summary.data.lessons.isEmpty)
            #expect(container.summary.data.reviews.isEmpty)
            #expect(container.summary.data.nextReviewsAt == nil)

            let today = container.makeDashboardViewModel()
            let progress = container.makeProgressOverviewViewModel()
            let catalog = container.makeSubjectCatalogViewModel()
            let extra = container.makeExtraStudyViewModel()
            for read in 0...1 {
                if read == 0 {
                    await today.load()
                    await progress.load()
                } else {
                    await today.refresh()
                    await progress.refresh()
                }
                await catalog.load(level: 1)
                await extra.load(now: container.clock.date)

                #expect(today.state == .loaded)
                #expect(today.refreshErrorMessage == nil)
                #expect(today.forecast?.availableLessonsCount == 0)
                #expect(today.forecast?.availableReviewsCount == 0)
                #expect(today.forecast?.hourlyReviews.isEmpty == true)
                #expect(today.forecast?.nextReviewsAt == nil)
                #expect(today.assignmentForecast?.availableNowCount == 0)
                #expect(today.assignmentForecast?.dailyReviews.allSatisfy {
                    $0.incomingCount == 0 && $0.cumulativeCount == 0
                } == true)
                #expect(today.progress?.currentLevel == 1)
                #expect(today.progress?.radicalProgress == .empty)
                #expect(today.progress?.kanjiProgress == .empty)
                #expect(today.progress?.vocabularyProgress == .empty)
                #expect(today.progress?.srsStageCounts == .empty)
                #expect(today.progress?.reviewsCompletedToday == 0)
                #expect(today.progress?.reviewsCompletedPreviousDay == 0)
                #expect(today.extraStudyState == .loaded(.empty))

                #expect(progress.state == .loaded)
                #expect(progress.errorMessage == nil)
                #expect(progress.snapshot?.currentLevel == 1)
                #expect(progress.snapshot?.subjects.isEmpty == true)
                #expect(progress.snapshot?.assignments.isEmpty == true)
                #expect(progress.snapshot?.activityByDay.isEmpty == true)
                #expect(progress.snapshot?.daysStudied == 0)
                #expect(progress.snapshot?.periodSummaries[.allTime]?.completed == 0)
                #expect(progress.snapshot?.srsCategories.values.allSatisfy { $0.total == 0 } == true)
                #expect(progress.snapshot?.lastSyncDate == nil)
                #expect(progress.snapshot?.currentLevelProgress.radicals == .empty)
                #expect(progress.snapshot?.currentLevelProgress.kanji == .empty)
                #expect(progress.snapshot?.currentLevelProgress.vocabulary == .empty)
                if let profile = container.studyProfile {
                    #expect(progress.heatMapViewModel.calendar.identifier == profile.calendar.identifier)
                    #expect(progress.heatMapViewModel.calendar.timeZone == profile.calendar.timeZone)
                }
                if reconstruction == 0 && read == 0 {
                    originalProgress = progress.snapshot
                } else {
                    #expect(progress.snapshot == originalProgress)
                }

                #expect(catalog.state == .empty)
                #expect(catalog.subjects.isEmpty)
                #expect(catalog.lastSyncDate == nil)
                #expect(extra.state == .loaded)
                #expect(extra.snapshot == .empty)
                #expect(try await container.accountProjection?.snapshot() == account)
            }

            let lessons = container.makeLessonsViewModel()
            await lessons.load()
            #expect(lessons.state == .empty)
            let reviews = container.makeReviewsViewModel()
            await reviews.load()
            #expect(reviews.state == .empty)
            #expect(try await container.accountProjection?.snapshot() == account)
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
