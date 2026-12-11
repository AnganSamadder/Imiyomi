import XCTest
import Foundation
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
final class FixtureHistoryLessonReplayAdmissionTests: XCTestCase {
    private let flag = "-FixtureHistoryLessonReplay"

    func test_dedicatedSeedHasRealRelatedReviewSubjectsAndSeparateLessonAssignments() async throws {
        let runID = freshRunID()
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let container = try makeContainer(runID: runID)
        let projection = try XCTUnwrap(container.accountProjection)
        let account = try await projection.snapshot()
        let entries = try XCTUnwrap(container.reviewFixture).queueEntries
        XCTAssertEqual(entries.map(\.assignment.id), [6101, 6102, 6103, 6104])
        XCTAssertEqual(entries.map(\.subject.id), [301, 302, 303, 151])
        XCTAssertEqual(entries.map(\.subject.primaryMeaning), ["Room", "Part", "Roof", "Speech"])
        XCTAssertEqual(container.studyProfile?.accountKind, "historyLessonReplay")
        XCTAssertFalse(container.usesCanonicalCommonNamedAccount)
        XCTAssertTrue(account.reviews.isEmpty, "History must come from grading, never preloaded attempts.")
        XCTAssertEqual(container.lessonQueue.map(\.assignmentID), [42, 43, 44])
        XCTAssertEqual(container.lessonQueue.map(\.subject.id), [100, 101, 102])
        XCTAssertEqual(Set(account.assignments.map(\.id)), Set([6101, 6102, 6103, 6104, 42, 43, 44]))
        for entry in entries {
            XCTAssertEqual(account.assignments.first { $0.id == entry.assignment.id }, entry.assignment)
            XCTAssertEqual(account.subjects.first { $0.id == entry.subject.id }, entry.subject)
        }
        let reviews = container.makeReviewsViewModel()
        await reviews.load()
        XCTAssertEqual(reviews.state, .ready)
        XCTAssertEqual(reviews.currentSubject?.id, 301)
        let targets = await reviews.fetchRelatedSubjects(ids: [302, 303])
        XCTAssertEqual(Set(targets.map(\.id)), Set([302, 303]))
        let snapshot = try await container.makeFixtureReviewSessionRepository().fetchReviewSession()
        XCTAssertTrue(try XCTUnwrap(snapshot).attemptHistory.isEmpty)
        XCTAssertTrue(container.isolation.snapshot().externalRequests.isEmpty)
    }

    func test_mixedSelectorsAreRefusedBeforeAnyNamespaceWrite() throws {
        for preserveExisting in [false, true] {
            for selector in ["-UITestScenario", "-FixtureReviewSingleRadical",
                             FixtureScriptLaunchSelection.argument, "-FixtureReviewSubmissionRateLimitedOnce",
                             "-FixtureLessonRelatedReplay", flag] {
                let runID = freshRunID()
                defer { RootAppRuntime.disposeFixtureState(runID: runID) }
                let defaults = try fixtureDefaults(runID)
                if preserveExisting { defaults.set(Data([0, 17, 255]), forKey: "preserved-state") }
                let before = domain(runID)
                XCTAssertThrowsError(try makeContainer(runID: runID, extraArguments: [selector])) { error in
                    guard case UITestFixtureAccountProjectionStore.StoreError.accountAdmissionUnavailable = error else {
                        return XCTFail("Expected selector admission refusal, received \(error).")
                    }
                }
                XCTAssertTrue(domain(runID).isEqual(before), "Rejected selector \(selector) wrote state.")
            }
        }
    }

    func test_dedicatedSelectorRequiresAuthenticatedNamedActiveAccount() throws {
        let invalidArguments = [
            ["-UITesting", "-FixtureAccount", flag],
            ["-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated", flag],
            ["-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
             "-FixtureAccountScenario", "highWorkload", flag]
        ]
        for preserveExisting in [false, true] {
            for arguments in invalidArguments {
                let runID = freshRunID()
                defer { RootAppRuntime.disposeFixtureState(runID: runID) }
                let defaults = try fixtureDefaults(runID)
                if preserveExisting { defaults.set("keep", forKey: "preserved-state") }
                let before = domain(runID)
                XCTAssertThrowsError(try validatedContainer(runID: runID, arguments: arguments))
                XCTAssertTrue(domain(runID).isEqual(before))
            }
        }
    }

    func test_rootPreflightRejectsMixedResetBeforeClearingPreservedNamespaces() throws {
        for selector in [flag, "-FixtureLessonRelatedReplay"] {
            let runID = freshRunID()
            defer { RootAppRuntime.disposeFixtureState(runID: runID) }
            let themeSuite = "WaniKani.Fixtures.Theme.\(runID)"
            let theme = try XCTUnwrap(UserDefaults(suiteName: themeSuite))
            theme.set(Data([1, 2, 3]), forKey: "preserved-theme")
            _ = try makeContainer(runID: runID)
            let before = domain(runID)
            let themeBefore = theme.persistentDomain(forName: themeSuite) ?? [:]
            let arguments = ["-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                             "-FixtureAccountScenario", "activeMidLevel", flag,
                             "-FixtureResetPersistentState", selector]
            XCTAssertThrowsError(try RootAppRuntime.prepareFixtureNamespace(
                scenario: .activeMidLevel, arguments: arguments, runID: runID
            ))
            XCTAssertTrue(domain(runID).isEqual(before))
            XCTAssertTrue(NSDictionary(dictionary: theme.persistentDomain(forName: themeSuite) ?? [:])
                .isEqual(to: themeBefore))
        }
    }

    func test_rootPreflightKeepsAuthorizedValidReset() throws {
        let runID = freshRunID()
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        _ = try makeContainer(runID: runID)
        XCTAssertGreaterThan(domain(runID).count, 0)
        try RootAppRuntime.prepareFixtureNamespace(
            scenario: .activeMidLevel,
            arguments: ["-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                        "-FixtureAccountScenario", "activeMidLevel", flag, "-FixtureResetPersistentState"],
            runID: runID
        )
        XCTAssertEqual(domain(runID).count, 0)
        _ = try makeContainer(runID: runID)
    }

    func test_dedicatedAndOrdinaryNamespacesCannotBeReinterpretedInEitherDirection() throws {
        for dedicatedFirst in [false, true] {
            let runID = freshRunID()
            defer { RootAppRuntime.disposeFixtureState(runID: runID) }
            _ = try makeContainer(runID: runID, dedicated: dedicatedFirst)
            let before = domain(runID)
            XCTAssertThrowsError(try makeContainer(runID: runID, dedicated: !dedicatedFirst))
            XCTAssertTrue(domain(runID).isEqual(before))
        }
    }

    func test_changedDedicatedSeedRevisionIsRefusedWithoutRewritingState() throws {
        let runID = freshRunID()
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        _ = try makeContainer(runID: runID)
        let defaults = try fixtureDefaults(runID)
        let key = "FixtureAccount.confirmedProjection.v1"
        let bytes = try XCTUnwrap(defaults.data(forKey: key))
        var envelope = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        XCTAssertEqual(envelope["seedRevision"] as? Int, 1)
        envelope["seedRevision"] = 2
        defaults.set(try JSONSerialization.data(withJSONObject: envelope), forKey: key)
        let before = domain(runID)
        XCTAssertThrowsError(try makeContainer(runID: runID))
        XCTAssertTrue(domain(runID).isEqual(before))
    }

    func test_ordinaryAndExistingRelatedReplayKeepTheirCanonicalSeeds() async throws {
        let runIDs = (0..<3).map { _ in freshRunID() }
        defer { runIDs.forEach { RootAppRuntime.disposeFixtureState(runID: $0) } }
        let ordinary = try makeContainer(runID: runIDs[0], dedicated: false)
        let related = try makeContainer(runID: runIDs[1], dedicated: false,
                                        extraArguments: ["-FixtureLessonRelatedReplay"])
        let before = domain(runIDs[0])
        _ = try makeContainer(runID: runIDs[2])
        let ordinaryProjection = try XCTUnwrap(ordinary.accountProjection)
        let relatedProjection = try XCTUnwrap(related.accountProjection)
        let ordinaryAccount = try await ordinaryProjection.snapshot()
        let relatedAccount = try await relatedProjection.snapshot()
        XCTAssertEqual(ordinaryAccount, relatedAccount)
        XCTAssertEqual(ordinary.studyProfile, related.studyProfile)
        XCTAssertEqual(ordinary.studyProfile?.accountKind, "activeMidLevel")
        XCTAssertTrue(ordinary.usesCanonicalCommonNamedAccount)
        XCTAssertTrue(related.usesCanonicalCommonNamedAccount)
        XCTAssertEqual(ordinary.lessonQueue, related.lessonQueue)
        XCTAssertEqual(ordinary.lessonRelatedSubjects, related.lessonRelatedSubjects)
        XCTAssertEqual(ordinary.reviewFixture?.queueEntries.map(\.subject),
                       related.reviewFixture?.queueEntries.map(\.subject))
        XCTAssertTrue(try XCTUnwrap(ordinary.reviewFixture).queueEntries.allSatisfy {
            $0.subject.componentSubjectIDs.isEmpty && $0.subject.amalgamationSubjectIDs.isEmpty
        })
        let today = related.makeDashboardViewModel()
        await today.load()
        XCTAssertEqual(today.recentMistakesContentReplayRequest?.orderedSubjectIDs, [100, 101, 102])
        XCTAssertTrue(domain(runIDs[0]).isEqual(before))
    }
}

private extension FixtureHistoryLessonReplayAdmissionTests {
    func makeContainer(
        runID: String, dedicated: Bool = true, extraArguments: [String] = []
    ) throws -> UITestDashboardAppContainer {
        try validatedContainer(runID: runID, arguments: [
            "-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
            "-FixtureAccountScenario", "activeMidLevel"
        ] + (dedicated ? [flag] : []) + extraArguments)
    }

    func validatedContainer(runID: String, arguments: [String]) throws -> UITestDashboardAppContainer {
        let environment = ["WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
                           "WANIKANI_NETWORK_DENY_ALL": "1"]
        XCTAssertEqual(NetworkRequestPolicy.resolved(arguments: arguments, environment: environment), .denyAll)
        return try UITestDashboardFixture.makeValidatedContainer(
            for: .activeMidLevel, fixtureScenario: .activeMidLevel, fixtureRunID: runID,
            arguments: arguments, audioAssetProvider: FixtureSilentAudioAssetWriter()
        )
    }

    func freshRunID() -> String { "history-replay-\(UUID().uuidString)" }

    func fixtureDefaults(_ runID: String) throws -> UserDefaults {
        try XCTUnwrap(UserDefaults(suiteName: "WaniKani.Fixtures.Account.\(runID)"))
    }

    func domain(_ runID: String) -> NSDictionary {
        let suite = "WaniKani.Fixtures.Account.\(runID)"
        return NSDictionary(dictionary: UserDefaults(suiteName: suite)?.persistentDomain(forName: suite) ?? [:])
    }

}
