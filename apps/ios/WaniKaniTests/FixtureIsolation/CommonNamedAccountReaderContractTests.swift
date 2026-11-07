import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct CommonNamedAccountReaderContractTests {
    private let projectionKey = "FixtureAccount.confirmedProjection.v1"

    @Test("Ordinary named roots agree on absent lifetime history and declared subject ownership",
          arguments: [FixtureAccountScenario.activeMidLevel, .emptyQueues, .highWorkload])
    func test_namedAccount_rootReaders_preserveHistoryAndReferenceCoherence(
        _ scenario: FixtureAccountScenario
    ) async throws {
        let runID = "common-readers-\(scenario.rawValue)-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let runtime = makeRoot(scenario: scenario, runID: runID)
        let container = try #require(runtime.container as? UITestDashboardAppContainer)
        let projection = try #require(container.accountProjection)
        let account = try await projection.snapshot()
        try await expectReaders(scenario: scenario, container: container, account: account)
        let after = try await projection.snapshot()
        #expect(after == account)
        expectIsolated(container.isolation)
    }

    @Test("Named roots restore identical accounts and refuse prior admission revisions without writes",
          arguments: [FixtureAccountScenario.activeMidLevel, .emptyQueues, .highWorkload])
    func test_namedAccount_reconstruction_preservesBytesAndRefusesPriorRevision(
        _ scenario: FixtureAccountScenario
    ) async throws {
        let runID = "common-restoration-\(scenario.rawValue)-\(UUID().uuidString)"
        let priorRunID = "common-prior-revision-\(scenario.rawValue)-\(UUID().uuidString)"
        defer {
            RootAppRuntime.disposeFixtureState(runID: runID)
            RootAppRuntime.disposeFixtureState(runID: priorRunID)
        }
        let runtime = makeRoot(scenario: scenario, runID: runID)
        let container = try #require(runtime.container as? UITestDashboardAppContainer)
        let projection = try #require(container.accountProjection)
        let profile = try #require(container.studyProfile)
        let account = try await projection.snapshot()
        let suite = "WaniKani.Fixtures.Account.\(runID)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let originalBytes = try #require(defaults.data(forKey: projectionKey))
        try await expectReaders(scenario: scenario, container: container, account: account)
        #expect(defaults.data(forKey: projectionKey) == originalBytes)

        // Reader loads are awaited to completion; no held script or timer is introduced.
        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let restoredRuntime = makeRoot(scenario: scenario, runID: runID)
        let restored = try #require(restoredRuntime.container as? UITestDashboardAppContainer)
        let restoredProjection = try #require(restored.accountProjection)
        let restoredAccount = try await restoredProjection.snapshot()
        #expect(restoredAccount == account)
        #expect(restored.studyProfile == profile)
        #expect(defaults.data(forKey: projectionKey) == originalBytes)
        try await expectReaders(scenario: scenario, container: restored, account: account)
        #expect(defaults.data(forKey: projectionKey) == originalBytes)
        expectIsolated(container.isolation)
        expectIsolated(restored.isolation)

        // Establish an earlier envelope through typed existing store seams only.
        // The account value is real root output; compatibility is tested by revision,
        // not by handwritten envelope JSON or a new seed implementation in this test.
        switch scenario {
        case .activeMidLevel, .emptyQueues:
            _ = try UITestFixtureAccountProjectionStore.admitInitialAccount(
                runID: priorRunID, seed: account, studyProfile: profile,
                seedRevision: scenario == .activeMidLevel ? 1 : 2
            )
        case .highWorkload:
            let prior = UITestFixtureAccountProjectionStore(
                runID: priorRunID, seed: account, studyProfile: profile
            )
            _ = try await prior.snapshot() // Prior high-workload admission had nil revision.
        default:
            Issue.record("Only the three ordinary named profiles belong to this contract.")
            return
        }
        let priorSuite = "WaniKani.Fixtures.Account.\(priorRunID)"
        let priorDefaults = try #require(UserDefaults(suiteName: priorSuite))
        let preserved = try #require(priorDefaults.persistentDomain(forName: priorSuite))
        let preservedBytes = try #require(priorDefaults.data(forKey: projectionKey))
        let isolation = FixtureIsolationBoundary()
        do {
            _ = try UITestDashboardFixture.makeValidatedContainer(
                for: scenario.legacyScenario, fixtureScenario: scenario,
                isolation: isolation, fixtureRunID: priorRunID,
                arguments: arguments(for: scenario),
                audioAssetProvider: FixtureSilentAudioAssetWriter()
            )
            Issue.record("A revised named root must refuse the prior revision before metadata writes.")
        } catch UITestFixtureAccountProjectionStore.StoreError.accountAdmissionUnavailable {
            // Expected: the selected account cannot reinterpret a preserved envelope.
        } catch {
            Issue.record("Expected accountAdmissionUnavailable, received \(error).")
        }
        let afterRefusal = priorDefaults.persistentDomain(forName: priorSuite) ?? [:]
        #expect(NSDictionary(dictionary: afterRefusal).isEqual(NSDictionary(dictionary: preserved)))
        #expect(priorDefaults.data(forKey: projectionKey) == preservedBytes)
        expectIsolated(isolation)
    }

    @Test("High-workload revision one is refused without changing preserved account bytes")
    func highWorkloadRevisionOneCannotBeReinterpreted() async throws {
        let seedID = "workload-seed-\(UUID().uuidString)"
        let oldID = "workload-old-\(UUID().uuidString)"
        defer {
            RootAppRuntime.disposeFixtureState(runID: seedID)
            RootAppRuntime.disposeFixtureState(runID: oldID)
        }
        let root = makeRoot(scenario: .highWorkload, runID: seedID)
        let container = try #require(root.container as? UITestDashboardAppContainer)
        let projection = try #require(container.accountProjection)
        let account = try await projection.snapshot()
        let profile = try #require(container.studyProfile)
        _ = try UITestFixtureAccountProjectionStore.admitInitialAccount(runID: oldID, seed: account,
            studyProfile: profile, seedRevision: 1)
        let suite = "WaniKani.Fixtures.Account.\(oldID)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let before = try #require(defaults.persistentDomain(forName: suite))
        do {
            _ = try UITestDashboardFixture.makeValidatedContainer(
                for: FixtureAccountScenario.highWorkload.legacyScenario,
                fixtureScenario: .highWorkload, isolation: FixtureIsolationBoundary(), fixtureRunID: oldID,
                arguments: arguments(for: .highWorkload), audioAssetProvider: FixtureSilentAudioAssetWriter())
            Issue.record("Revision one must not acquire the revised search catalog.")
        } catch UITestFixtureAccountProjectionStore.StoreError.accountAdmissionUnavailable {}
        let after = defaults.persistentDomain(forName: suite) ?? [:]
        #expect(NSDictionary(dictionary: after).isEqual(NSDictionary(dictionary: before)))
    }

    private func makeRoot(scenario: FixtureAccountScenario, runID: String) -> RootAppRuntime {
        let launchArguments = arguments(for: scenario)
        let environment = [
            "WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
            "WANIKANI_NETWORK_DENY_ALL": "1"
        ]
        let policy = NetworkRequestPolicy.resolved(arguments: launchArguments, environment: environment)
        #expect(policy == .denyAll)
        let runtime = RootAppRuntime.make(
            arguments: launchArguments, environment: environment,
            makeProductionRuntime: {
                preconditionFailure("Common named-account contracts must not construct production dependencies.")
            }
        )
        #expect(runtime.isFixture)
        return runtime
    }

    private func arguments(for scenario: FixtureAccountScenario) -> [String] {
        ["-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
         "-FixtureAccountScenario", scenario.rawValue]
    }

    private func expectReaders(
        scenario: FixtureAccountScenario,
        container: UITestDashboardAppContainer,
        account: HermeticFixtureAccountProjection
    ) async throws {
        let profile = try #require(container.studyProfile)
        if scenario == .highWorkload {
            #expect(account.subjects.count == 620)
            #expect(Set(account.subjects.map(\.id)).count == 620)
            let referenceIDs = Set(HermeticHighWorkloadSubjectCatalog.referenceSubjectIDs)
            #expect(account.subjects.filter { referenceIDs.contains($0.id) }.count == 300)
            #expect(account.subjects.filter { referenceIDs.contains($0.id) }.allSatisfy { $0.catalogState == .locked })
            #expect(account.assignments.allSatisfy { !referenceIDs.contains($0.subjectID) })
        }
        #expect(profile.accountKind == scenario.rawValue)
        #expect(profile.studyDate == container.clock.date)
        #expect(account.currentLevel == (scenario == .highWorkload ? 1 : 4))
        #expect(account.assignments.count == (scenario == .highWorkload ? 320
            : (scenario == .emptyQueues ? 26 : 29)))
        #expect(account.reviews.count == 32)
        let expectedAssignmentIDs = scenario == .highWorkload
            ? Array(1_000...1_239) + Array(10_000...10_079)
            : Array(10...35) + (scenario == .emptyQueues ? [] : [42, 43, 44])
        #expect(account.assignments.map(\.id) == expectedAssignmentIDs)
        #expect(account.reviews.allSatisfy {
            $0.startingSRSStage == 1 && $0.endingSRSStage == 2
        })
        #expect(account.reviews.filter { $0.incorrectMeaningAnswers == 1 }.count == 4)
        #expect(account.reviews.allSatisfy { $0.incorrectReadingAnswers == 0 })
        #expect(account.lastFullSyncDate == profile.studyDate.addingTimeInterval(-300))
        let projection = try #require(container.accountProjection)
        let expected = ProgressSnapshot(
            currentLevel: account.currentLevel, accountStartedAt: nil,
            subjects: account.subjects, assignments: account.assignments,
            reviews: account.reviews, reviewStatistics: [],
            lastSyncDate: account.lastFullSyncDate, now: profile.studyDate,
            calendar: profile.calendar
        )
        let progress = container.makeProgressOverviewViewModel()
        let dashboard = container.makeDashboardViewModel()
        for read in 0...1 {
            if read == 0 {
                await progress.load()
                await dashboard.load()
            } else {
                await progress.refresh()
                await dashboard.refresh()
            }
            try #require(progress.state == .loaded)
            try #require(dashboard.state == .loaded)
            let snapshot = try #require(progress.snapshot)
            // These are behavioral baseline failures, not missing future symbols.
            #expect(snapshot.hasReviewStatisticHistory == false,
                "Retained Review events do not declare lifetime accuracy or streak records.")
            #expect(snapshot.accountStartedAt == nil,
                "A fixed study clock does not declare a registration date.")
            #expect(snapshot.criticalItems.isEmpty)
            #expect(snapshot.subjects == account.subjects)
            #expect(snapshot.assignments == account.assignments.filter { $0.hidden == false })
            #expect(snapshot.referenceDate == profile.studyDate)
            #expect(snapshot.lastSyncDate == account.lastFullSyncDate)
            #expect(snapshot.srsCategories == expected.srsCategories)
            #expect(snapshot.activityByDay == expected.activityByDay)
            #expect(snapshot.periodSummaries == expected.periodSummaries)
            #expect(snapshot.periodSummaries[.allTime]?.completed == 32)
            #expect(snapshot.periodSummaries[.allTime]?.correctPercentage != nil)
            #expect(snapshot.recentlyUnlocked == expected.recentlyUnlocked)
            #expect(snapshot.recentlyBurned.isEmpty)
            #expect(progress.errorMessage == nil)
            #expect(dashboard.refreshErrorMessage == nil)
            #expect(dashboard.forecast?.availableLessonsCount == (scenario == .highWorkload ? 80
                : (scenario == .emptyQueues ? 0 : 3)))
            #expect(dashboard.forecast?.availableReviewsCount == (scenario == .highWorkload ? 200
                : (scenario == .emptyQueues ? 0 : 12)))
            #expect(dashboard.progress?.srsStageCounts == SRSStageCounts(
                apprentice: scenario == .highWorkload ? 240 : 10,
                guru: scenario == .highWorkload ? 0 : 12,
                master: scenario == .highWorkload ? 0 : 3,
                enlightened: scenario == .highWorkload ? 0 : 1, burned: 0
            ))
            #expect(dashboard.progress?.reviewsCompletedToday == 18)
            #expect(dashboard.progress?.reviewsCompletedPreviousDay == 14)
            guard case .loaded(let availability) = dashboard.extraStudyState else {
                Issue.record("Today must expose account-backed Extra Study availability.")
                return
            }
            #expect(availability.recentLessons.map(\.id) == (scenario == .highWorkload
                ? Array(1_000...1_239) : [10, 11, 12, 13, 22, 23, 27, 30, 31, 34]))
            #expect(availability.recentMistakes.map(\.id) == (scenario == .highWorkload
                ? [1_000, 1_008, 1_016] : [10, 18, 26]))
            #expect(availability.burnedItems.isEmpty)
        }

        let assignmentsBySubject = Dictionary(uniqueKeysWithValues:
            account.assignments.map { ($0.subjectID, $0) })
        for subject in account.subjects {
            #expect(subject.catalogState == (assignmentsBySubject[subject.id]
                .map { SubjectCatalogState(assignment: $0) } ?? .locked))
        }
        let sampleID = scenario == .highWorkload ? 9_180 : 302
        let sample = try #require(account.subjects.first { $0.id == sampleID })
        let catalog = container.makeSubjectCatalogViewModel()
        await catalog.load(level: sample.level)
        try #require(catalog.state == .loaded)
        #expect(catalog.subjects.first { $0.id == sampleID } == sample)
        #expect(catalog.lastSyncDate == account.lastFullSyncDate)
        let search = container.makeSubjectSearchViewModel()
        await search.searchImmediately(query: sample.slug)
        #expect(search.results.first { $0.id == sampleID } == sample)
        let detail = container.makeSubjectDetailViewModel(subjectID: sampleID)
        await detail.load()
        try #require(detail.state == .loaded)
        #expect(detail.subject == sample)
        #expect(detail.assignment == assignmentsBySubject[sampleID])
        #expect(detail.reviewStatistic == nil,
            "Detail must not inherit diagnostic Part accuracy or invented lifetime records.")
        #expect(detail.progressError == nil)
        #expect(detail.statisticsError == nil)
        #expect(detail.lastSyncDate == account.lastFullSyncDate)
        if scenario != .highWorkload {
            #expect(sample.catalogState == .locked)
            #expect(detail.assignment == nil)
            #expect(account.subjects.first { $0.id == 303 }?.catalogState == .locked)
        } else {
            #expect(sample.catalogState == .locked)
            #expect(detail.assignment == nil)
        }

        let lessons = try await container.makeFixtureLessonSessionRepository().fetchAvailableLessonQueue()
        let reviews = try await container.makeFixtureReviewSessionRepository().startReviewSession()
        let expectedLessons: [[Int]]
        let expectedReviews: [[Int]]
        switch scenario {
        case .activeMidLevel:
            expectedLessons = [[42, 100], [43, 101], [44, 102]]
            expectedReviews = (10...21).map { [$0, $0] }
        case .emptyQueues:
            expectedLessons = []
            expectedReviews = []
        case .highWorkload:
            expectedLessons = (0..<80).map { [10_000 + $0, 8_000 + $0] }
            expectedReviews = (1_000...1_199).map { [$0, $0] }
        default:
            Issue.record("Unexpected profile in common account queue contract.")
            return
        }
        #expect(lessons.map { [$0.assignmentID, $0.subject.id] } == expectedLessons)
        #expect(reviews.map { [$0.id, $0.subjectID] } == expectedReviews)
        #expect(reviews.allSatisfy { assignmentsBySubject[$0.subjectID] == $0 })
        #expect(lessons.allSatisfy { assignmentsBySubject[$0.subject.id]?.id == $0.assignmentID })
        let statistics = try await projection.accountAndReviewStatistics()
        #expect((statistics.statistics ?? []).isEmpty)
        let after = try await projection.snapshot()
        #expect(after == account)
    }

    private func expectIsolated(_ isolation: FixtureIsolationBoundary) {
        let snapshot = isolation.snapshot()
        #expect(snapshot.externalRequests.isEmpty)
        #expect(snapshot.records.filter {
            [.lessonCompletion, .reviewSubmission].contains($0.kind)
        }.isEmpty)
    }
}
