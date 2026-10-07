import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
struct FixtureProgressRetainedActivityTests {
    @Test(arguments: ["missingCatalog", "unknownCurrent", "unknownPrevious", "emptyLocalHistory"])
    func test_retainedActivityProbe_actualRoot_preservesCountsAndPartialCoverage(mode: String) async throws {
        let runID = "progress-retained-root-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        var original: ProgressSnapshot?
        for reconstruction in 0...1 {
            if reconstruction == 1 { RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID) }
            let runtime = makeRuntime(runID: runID, mode: mode)
            let model = runtime.container.makeProgressOverviewViewModel()
            await model.load()
            let snapshot = try #require(model.snapshot)
            let summary = snapshot.summary(for: .today)
            #expect(model.state == .loaded)
            #expect(model.hasCompleteStudyHistory == false)
            #expect(snapshot.activityCoverage == .retainedLocalHistory)
            if mode == "emptyLocalHistory" {
                #expect(summary.completed == 0 && summary.previousCompleted == 0)
                #expect(snapshot.activityByDay.isEmpty)
                #expect(ProgressEmptyStatePresentation.resolve(for: snapshot) == .noHistory)
            } else {
                #expect(summary.completed == 2 && summary.previousCompleted == 1)
                #expect(snapshot.daysStudied == 2)
                #expect(summary.correctPercentage == (mode == "unknownPrevious" ? 67 : nil))
                #expect(summary.previousCorrectPercentage == (mode == "unknownCurrent" ? 100 : nil))
                #expect(ProgressEmptyStatePresentation.showsRetainedActivity(for: snapshot))
            }
            await model.refresh()
            #expect(model.snapshot == snapshot)
            #expect(model.errorMessage == nil)
            if reconstruction == 0 { original = snapshot } else { #expect(snapshot == original) }
            #expect(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
            #expect(runtime.fixtureIsolation?.snapshot().records.isEmpty == true)
        }
    }

    @Test
    func test_retainedActivityProbe_midnightBoundary_preservesAdjacentPeriodsAcrossRestoration() async throws {
        let runID = "progress-retained-midnight-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        var original: ProgressSnapshot?
        for reconstruction in 0...1 {
            if reconstruction == 1 { RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID) }
            let runtime = makeRuntime(runID: runID, mode: "midnightBoundary")
            let model = runtime.container.makeProgressOverviewViewModel()
            await model.load()
            let snapshot = try #require(model.snapshot)
            let today = snapshot.summary(for: .today)
            #expect(today.completed == 1 && today.previousCompleted == 1)
            #expect(today.correctPercentage == 50 && today.previousCorrectPercentage == 100)
            #expect(snapshot.summary(for: .allTime).completed == 2)
            #expect(snapshot.daysStudied == 2)
            #expect(snapshot.activityCoverage == .retainedLocalHistory)
            await model.refresh()
            #expect(model.snapshot == snapshot)
            #expect(model.errorMessage == nil)
            if reconstruction == 0 { original = snapshot } else { #expect(snapshot == original) }
            #expect(runtime.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
            #expect(runtime.fixtureIsolation?.snapshot().records.isEmpty == true)
        }
    }

    @Test
    func test_retainedActivityProbe_checkedRefreshFailure_retainsFactsAndRecovers() async throws {
        let runID = "progress-retained-error-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let runtime = makeRuntime(runID: runID, mode: "refreshReadFailsOnce")
        let model = runtime.container.makeProgressOverviewViewModel()
        await model.load()
        let original = try #require(model.snapshot)
        #expect(original.summary(for: .today).completed == 2)
        await model.refresh()
        #expect(model.state == .loaded)
        #expect(model.snapshot == original)
        #expect(model.errorMessage == RetainedReviewActivityReadError.missingCompletionDate.localizedDescription)
        await model.refresh()
        #expect(model.snapshot == original)
        #expect(model.errorMessage == nil)
        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let restored = makeRuntime(runID: runID, mode: "refreshReadFailsOnce")
        let restoredModel = restored.container.makeProgressOverviewViewModel()
        await restoredModel.load()
        #expect(restoredModel.snapshot == original)
        for root in [runtime, restored] {
            #expect(root.fixtureIsolation?.snapshot().externalRequests.isEmpty == true)
            #expect(root.fixtureIsolation?.snapshot().records.isEmpty == true)
        }
    }

    @Test(arguments: [
        ["-FixtureProgressRetainedActivity"],
        ["-FixtureProgressRetainedActivity", "unrecognized-private-value"],
        ["-FixtureProgressRetainedActivity", "missingCatalog", "-FixtureProgressRetainedActivity", "missingCatalog"],
        ["-FixtureProgressRetainedActivity", "missingCatalog", "-FixtureProgressLongHistory"]
    ])
    func test_retainedActivityProbe_rejectedSelection_preservesNamespace(arguments: [String]) throws {
        let runID = "progress-retained-invalid-\(UUID().uuidString)"
        let suite = "WaniKani.Fixtures.Account.\(runID)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let sentinel = ["preserved-local-bytes": Data([0x03, 0x00, 0x7F])]
        defaults.setPersistentDomain(sentinel, forName: suite)
        let isolation = FixtureIsolationBoundary()
        do {
            _ = try UITestDashboardFixture.makeValidatedContainer(
                for: .activeMidLevel, fixtureScenario: .activeMidLevel,
                isolation: isolation, fixtureRunID: runID, arguments: arguments,
                audioAssetProvider: FixtureSilentAudioAssetWriter()
            )
            Issue.record("Invalid retained activity selection must fail before construction.")
        } catch is FixtureProgressRetainedActivitySelectionError {
            // Do not retain unknown argument contents in an error or log.
        } catch { Issue.record("Unexpected selector error type.") }
        #expect(NSDictionary(dictionary: defaults.persistentDomain(forName: suite) ?? [:])
            .isEqual(NSDictionary(dictionary: sentinel)))
        #expect(isolation.snapshot().externalRequests.isEmpty)
        #expect(isolation.snapshot().records.isEmpty)
    }

    private func makeRuntime(runID: String, mode: String) -> RootAppRuntime {
        RootAppRuntime.make(
            arguments: [
                "-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                "-FixtureAccountScenario", "activeMidLevel",
                "-FixtureProgressRetainedActivity", mode,
                "-FixtureProgressCorrectPercentage"
            ],
            environment: [
                "WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
                "WANIKANI_NETWORK_DENY_ALL": "1"
            ],
            makeProductionRuntime: {
                preconditionFailure("Retained activity probes must never construct production.")
            }
        )
    }
}
