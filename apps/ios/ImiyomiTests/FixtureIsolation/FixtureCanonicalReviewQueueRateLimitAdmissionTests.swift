import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct FixtureCanonicalReviewQueueRateLimitAdmissionTests {
    enum PreservedMarker: String, CaseIterable, Sendable {
        case missing, corrupt, mismatchedRevision
    }

    private let markerKey = "FixtureAccount.reviewQueueStart429.v1"
    private let projectionKey = "FixtureAccount.confirmedProjection.v1"
    private let studyDate = Date(timeIntervalSince1970: 1_736_956_800)
    private let arguments = [
        "-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
        "-FixtureAccountScenario", "rateLimited"
    ]

    @Test(arguments: PreservedMarker.allCases)
    func test_makeValidatedContainer_preservedQueueStartMarker_refusesBeforeAnyWrite(
        _ preservedMarker: PreservedMarker
    ) async throws {
        let runID = "review-queue-marker-admission-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let admitted = try makeAdmittedRoot(runID: runID)
        let store = try #require(admitted.accountProjection)
        let account = try await store.snapshot()
        try #require(account.currentLevel == 4)
        try #require(account.subjects.count == 51 && account.assignments.count == 29 && account.reviews.count == 32)
        try #require(await admitted.reviewQueueAttemptCount() == 0)
        let suite = "WaniKani.Fixtures.Account.\(runID)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let projectionBytes = try #require(defaults.data(forKey: projectionKey))
        let markerBytes = try #require(defaults.data(forKey: markerKey))
        let markerObject = try JSONSerialization.jsonObject(with: markerBytes)
        let initialMarker = try #require(markerObject as? [String: Any])
        try #require(initialMarker["formatVersion"] as? Int == 1)
        try #require(initialMarker["seedRevision"] as? Int == 1)
        try #require(initialMarker["consumed"] as? Bool == false)

        // Explicit wire-compatibility setup in this test's already admitted namespace.
        // Do not change the account/profile or consume its first queue failure.
        switch preservedMarker {
        case .missing:
            defaults.removeObject(forKey: markerKey)
        case .corrupt:
            defaults.set(Data([0xFF, 0x00, 0x5A, 0x81, 0x17]), forKey: markerKey)
        case .mismatchedRevision:
            var mismatched = initialMarker
            mismatched["seedRevision"] = 2
            let bytes = try JSONSerialization.data(withJSONObject: mismatched, options: [.sortedKeys])
            let decodedObject = try JSONSerialization.jsonObject(with: bytes)
            let decoded = try #require(decodedObject as? [String: Any])
            try #require(decoded["seedRevision"] as? Int == 2)
            try #require(NSDictionary(dictionary: decoded.filter { $0.key != "seedRevision" }).isEqual(
                NSDictionary(dictionary: initialMarker.filter { $0.key != "seedRevision" })
            ))
            defaults.set(bytes, forKey: markerKey)
        }
        defaults.set(Data([0, 255, 17, 33]), forKey: "AdmissionContract.unrelatedPreservedData")
        let before = try #require(defaults.persistentDomain(forName: suite))
        try #require(before[projectionKey] as? Data == projectionBytes)
        let isolation = FixtureIsolationBoundary()

        do {
            _ = try UITestDashboardFixture.makeValidatedContainer(
                for: .reviewRateLimited, fixtureScenario: .rateLimited,
                isolation: isolation, fixtureRunID: runID, arguments: arguments,
                audioAssetProvider: FixtureSilentAudioAssetWriter()
            )
            Issue.record("A preserved \(preservedMarker.rawValue) queue-start marker must refuse before constructor writes.")
        } catch UITestFixtureAccountProjectionStore.StoreError.accountAdmissionUnavailable {
            // Missing, corrupt and mismatched queue markers cannot authorize repair.
        } catch {
            Issue.record("Expected accountAdmissionUnavailable for \(preservedMarker.rawValue), received \(error).")
        }

        let after = defaults.persistentDomain(forName: suite) ?? [:]
        #expect(Set(after.keys) == Set(before.keys))
        #expect(NSDictionary(dictionary: after).isEqual(NSDictionary(dictionary: before)))
        #expect(after.compactMapValues { $0 as? Data } == before.compactMapValues { $0 as? Data })
        #expect(defaults.data(forKey: projectionKey) == projectionBytes)
        #expect(await admitted.reviewQueueAttemptCount() == 0)
        #expect(isolation.snapshot().records.isEmpty)
        #expect(isolation.snapshot().externalRequests.isEmpty)
        #expect(admitted.isolation.snapshot().records.isEmpty)
        #expect(admitted.isolation.snapshot().externalRequests.isEmpty)
    }

    @Test
    func test_queueStart_twoIndependentRoots_consumeOnlyOne429WithoutAccountMutation() async throws {
        let runID = "review-queue-marker-concurrent-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let first = try makeAdmittedRoot(runID: runID)
        RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
        let second = try makeAdmittedRoot(runID: runID)
        let firstStore = try #require(first.accountProjection)
        let secondStore = try #require(second.accountProjection)
        let before = try await firstStore.snapshot()
        try #require(before.currentLevel == 4)
        try #require(before.subjects.count == 51 && before.assignments.count == 29 && before.reviews.count == 32)
        try #require(before.lastFullSyncDate == studyDate.addingTimeInterval(-300))
        let secondBefore = try await secondStore.snapshot()
        try #require(secondBefore == before)
        try #require(await first.reviewQueueAttemptCount() == 0)
        try #require(await second.reviewQueueAttemptCount() == 0)
        let defaults = try #require(UserDefaults(suiteName: "WaniKani.Fixtures.Account.\(runID)"))
        let projectionBytes = try #require(defaults.data(forKey: projectionKey))
        let initialMarkerBytes = try #require(defaults.data(forKey: markerKey))
        let initialMarkerObject = try JSONSerialization.jsonObject(with: initialMarkerBytes)
        let initialMarker = try #require(initialMarkerObject as? [String: Any])
        try #require(initialMarker["consumed"] as? Bool == false)
        let firstRepository = first.makeFixtureReviewSessionRepository()
        let secondRepository = second.makeFixtureReviewSessionRepository()

        // This proves same-process repository consumption across independent roots.
        // It does not prove simultaneous ViewModel cooldown publication/enforcement
        // or coordination between separate OS processes sharing a run identifier.
        async let firstOutcome = queueStartOutcome(firstRepository)
        async let secondOutcome = queueStartOutcome(secondRepository)
        let outcomes = try await [firstOutcome, secondOutcome]
        #expect(outcomes.filter { $0 == .rateLimited(retryAfter: 3) }.count == 1)
        let queues = outcomes.compactMap { outcome -> [AssignmentSnapshot]? in
            guard case .queue(let assignments) = outcome else { return nil }
            return assignments
        }
        try #require(queues.count == 1)
        let queue = try #require(queues.first)
        #expect(queue.map(\.id) == [10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21])
        #expect(queue.map(\.subjectID) == [10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21])
        #expect(queue.map(\.srsStage) == [2, 2, 2, 2, 5, 5, 5, 5, 5, 5, 5, 5])
        #expect(await first.reviewQueueAttemptCount() == 1)
        #expect(await second.reviewQueueAttemptCount() == 1)
        let firstAfter = try await firstStore.snapshot()
        let secondAfter = try await secondStore.snapshot()
        #expect(firstAfter == before && secondAfter == before)
        #expect(defaults.data(forKey: projectionKey) == projectionBytes)
        let consumedBytes = try #require(defaults.data(forKey: markerKey))
        let consumedObject = try JSONSerialization.jsonObject(with: consumedBytes)
        let consumedMarker = try #require(consumedObject as? [String: Any])
        #expect(consumedMarker["consumed"] as? Bool == true)
        #expect(NSDictionary(dictionary: consumedMarker.filter { $0.key != "consumed" }).isEqual(
            NSDictionary(dictionary: initialMarker.filter { $0.key != "consumed" })
        ))

        for repository in [firstRepository, secondRepository] {
            let saved = try await repository.fetchReviewSession()
            let pending = try await repository.fetchPendingReviews()
            let mutations = try await repository.fetchReviewMutations()
            let active = try await repository.fetchActiveQueueItems()
            let accepted = await repository.acceptedReviewAssignmentIDs()
            #expect(saved == nil)
            #expect(pending.isEmpty && mutations.isEmpty && active.isEmpty && accepted.isEmpty)
        }
        #expect(defaults.object(forKey: "ReviewSession.submittedAssignmentIDs") == nil)
        #expect(defaults.object(forKey: "ReviewSession.acceptedSubmissions.v1") == nil)
        let audits = [first, second].map { $0.isolation.snapshot() }
        #expect(audits.allSatisfy { $0.records.isEmpty && $0.externalRequests.isEmpty })
    }

    private enum QueueStartOutcome: Equatable, Sendable {
        case rateLimited(retryAfter: Int)
        case queue([AssignmentSnapshot])
    }

    private func queueStartOutcome(
        _ repository: UITestReviewSessionRepository
    ) async throws -> QueueStartOutcome {
        do {
            return .queue(try await repository.startReviewSession())
        } catch NetworkError.rateLimited(let retryAfter) {
            return .rateLimited(retryAfter: retryAfter)
        }
    }

    private func makeAdmittedRoot(
        runID: String, sourceLocation: SourceLocation = #_sourceLocation
    ) throws -> UITestDashboardAppContainer {
        let environment = [
            "WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
            "WANIKANI_NETWORK_DENY_ALL": "1"
        ]
        try #require(NetworkRequestPolicy.resolved(
            arguments: arguments, environment: environment
        ) == .denyAll, sourceLocation: sourceLocation)
        let runtime = RootAppRuntime.make(
            arguments: arguments, environment: environment,
            fixtureReviewOperationalClock: { Date(timeIntervalSince1970: 1_800_000_000) },
            makeProductionRuntime: {
                preconditionFailure("Queue-start marker controls must not construct production dependencies.")
            }
        )
        try #require(runtime.isFixture, sourceLocation: sourceLocation)
        let container = try #require(runtime.container as? UITestDashboardAppContainer, sourceLocation: sourceLocation)
        let profile = try #require(container.studyProfile, sourceLocation: sourceLocation)
        try #require(profile.accountKind == "rateLimited", sourceLocation: sourceLocation)
        try #require(profile.studyDate == studyDate, sourceLocation: sourceLocation)
        try #require(profile.calendar.identifier == .gregorian, sourceLocation: sourceLocation)
        try #require(profile.calendar.timeZone == .gmt, sourceLocation: sourceLocation)
        try #require(container.clock.date == studyDate, sourceLocation: sourceLocation)
        try #require(container.declaredAccountLevel == 4, sourceLocation: sourceLocation)
        try #require(container.accountProjection != nil, sourceLocation: sourceLocation)
        return container
    }
}
