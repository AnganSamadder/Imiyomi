import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

struct FixtureStudyProfileAdmissionTests {
    enum PreservedState: CaseIterable, Sendable {
        case oldProjection
        case oldLessonSession
        case oldReviewAnswers
        case differentAccountKind
        case differentStudyDate
    }

    private let studyDate = Date(timeIntervalSince1970: 1_728_000_900)
    private let projectionKey = "FixtureAccount.confirmedProjection.v1"

    @MainActor
    @Test
    func routedRootRefusesOldLessonBytesBeforeQuarantiningThem() throws {
        let runID = "study-profile-old-lesson-reader-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let defaults = try #require(UserDefaults(suiteName: "WaniKani.Fixtures.Account.\(runID)"))
        let bytes = Data([255, 0, 17])
        // Legacy bytes must predate admission, not be injected after a valid
        // profile has already been persisted by the root constructor.
        defaults.set(bytes, forKey: "LessonSession.snapshot")
        defaults.set(Date(timeIntervalSince1970: 1_728_000_900), forKey: "preserved-legacy-date")
        let before = defaults.persistentDomain(forName: "WaniKani.Fixtures.Account.\(runID)") ?? [:]
        let isolation = FixtureIsolationBoundary()
        do {
            _ = try UITestDashboardFixture.makeValidatedContainer(
                for: .activeMidLevel, fixtureScenario: .activeMidLevel,
                isolation: isolation, fixtureRunID: runID,
                arguments: ["-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                            "-FixtureAccountScenario", FixtureAccountScenario.activeMidLevel.rawValue],
                audioAssetProvider: FixtureSilentAudioAssetWriter()
            )
            Issue.record("The routed root must refuse an old session before decoding or quarantining it.")
        } catch UITestFixtureAccountProjectionStore.StoreError.accountAdmissionUnavailable {
        } catch {
            Issue.record("Expected account admission refusal before quarantine, received \(error).")
        }
        let after = defaults.persistentDomain(forName: "WaniKani.Fixtures.Account.\(runID)") ?? [:]
        #expect(Set(after.keys) == Set(before.keys))
        #expect(NSDictionary(dictionary: after).isEqual(NSDictionary(dictionary: before)))
        #expect(defaults.data(forKey: "LessonSession.snapshot") == bytes)
        #expect(defaults.object(forKey: projectionKey) == nil)
        #expect(defaults.object(forKey: "LessonSession.persistence.quarantine.v1") == nil)
        #expect(isolation.snapshot().externalRequests.isEmpty)
        #expect(isolation.snapshot().records.filter {
            [.lessonCompletion, .reviewSubmission].contains($0.kind)
        }.isEmpty)
    }

    @MainActor
    @Test
    func admittedProfileQuarantinesCorruptLessonBytesWithoutChangingTheAccount() async throws {
        let runID = "study-profile-current-lesson-corruption-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let runtime = RootAppRuntime.make(
            arguments: ["-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated",
                        "-FixtureAccountScenario", FixtureAccountScenario.activeMidLevel.rawValue],
            environment: ["WANIKANI_UI_TEST_RUN_ID": runID, "WANIKANI_UI_TESTING": "1",
                          "WANIKANI_NETWORK_DENY_ALL": "1"],
            makeProductionRuntime: { preconditionFailure("Fixture admission cannot construct production.") }
        )
        let container = try #require(runtime.container as? UITestDashboardAppContainer)
        let suite = "WaniKani.Fixtures.Account.\(runID)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let accountBytes = try #require(defaults.data(forKey: projectionKey))
        let bytes = Data([255, 0, 17])
        defaults.set(bytes, forKey: "LessonSession.snapshot")
        let before = try #require(defaults.persistentDomain(forName: suite))
        let repository = container.makeFixtureLessonSessionRepository()

        for _ in 0...1 {
            do {
                _ = try await repository.loadPersistedLessonSession()
                Issue.record("Corrupt admitted Lesson state must stay blocked until explicit recovery.")
            } catch LessonSessionPersistenceError.corruptedSessionQuarantined {
            } catch {
                Issue.record("Expected current-profile quarantine, received \(error).")
            }
        }

        let after = defaults.persistentDomain(forName: suite) ?? [:]
        let quarantineKeys: Set<String> = ["LessonSession.snapshot",
            "LessonSession.persistence.quarantine.v1", "LessonSession.persistence.corrupt"]
        #expect(NSDictionary(dictionary: after.filter { !quarantineKeys.contains($0.key) })
            .isEqual(NSDictionary(dictionary: before.filter { !quarantineKeys.contains($0.key) })))
        #expect(defaults.data(forKey: projectionKey) == accountBytes)
        #expect(defaults.object(forKey: "LessonSession.snapshot") == nil)
        #expect(defaults.data(forKey: "LessonSession.persistence.quarantine.v1") == bytes)
        #expect(defaults.bool(forKey: "LessonSession.persistence.corrupt"))
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
        #expect(container.isolation.snapshot().records.filter {
            [.lessonCompletion, .reviewSubmission].contains($0.kind)
        }.isEmpty)
    }

    @Test(arguments: PreservedState.allCases)
    func newProfileRefusesPreservedStateWithoutRewritingAnyBytes(_ state: PreservedState) async throws {
        let runID = "study-profile-refusal-\(UUID().uuidString)"
        let suite = "WaniKani.Fixtures.Account.\(runID)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let seed = try makeSeed()
        let profile = UITestFixtureStudyProfile(accountKind: "activeMidLevel", studyDate: studyDate)

        switch state {
        case .oldProjection:
            defaults.set(try JSONEncoder().encode(LegacyEnvelope(account: seed)), forKey: projectionKey)
        case .oldLessonSession:
            let session = LessonSessionSnapshot(
                remainingAssignmentIDs: [42], phase: .studying, questionType: .meaning,
                currentStudyAssignmentID: 42
            )
            defaults.set(try JSONEncoder().encode(session), forKey: "LessonSession.snapshot")
        case .oldReviewAnswers:
            defaults.set(Data("""
                {"pendingReviews":[{"assignmentID":10,"subjectID":10,"subjectType":"radical",
                "hasReadings":false,"meaningCompleted":true,"readingCompleted":true,
                "incorrectMeaningAnswers":0,"incorrectReadingAnswers":0,"updatedAt":0}],
                "activeQueue":[],"reviewMutations":[]}
                """.utf8), forKey: "ReviewSession.answerState")
        case .differentAccountKind, .differentStudyDate:
            let previous = UITestFixtureStudyProfile(
                accountKind: state == .differentAccountKind ? "highWorkload" : "activeMidLevel",
                studyDate: state == .differentStudyDate ? studyDate.addingTimeInterval(-86_400) : studyDate
            )
            let oldStore = UITestFixtureAccountProjectionStore(
                runID: runID, seed: seed, studyProfile: previous
            )
            _ = try await oldStore.snapshot()
        }
        defaults.set(Data([0, 255, 17, 33]), forKey: "unrelated-preserved-fixture-data")
        let before = defaults.persistentDomain(forName: suite) ?? [:]
        let beforeBytes = before.compactMapValues { $0 as? Data }
        let store = UITestFixtureAccountProjectionStore(runID: runID, seed: seed, studyProfile: profile)

        do {
            _ = try await store.snapshot()
            Issue.record("An incompatible preserved account must refuse study-profile admission.")
        } catch UITestFixtureAccountProjectionStore.StoreError.studyProfileMismatch {
            // The expected admission failure must precede every storage write.
        } catch {
            Issue.record("Expected studyProfileMismatch, received \(error).")
        }

        let after = defaults.persistentDomain(forName: suite) ?? [:]
        #expect(Set(after.keys) == Set(before.keys))
        #expect(after.compactMapValues { $0 as? Data } == beforeBytes)
        #expect(after.count == beforeBytes.count)
    }

    @Test
    func freshProfileRestoresItsFixedStudyDayAndLegacyNilProfileStillLoads() async throws {
        let runID = "study-profile-fresh-\(UUID().uuidString)"
        let suite = "WaniKani.Fixtures.Account.\(runID)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let seed = try makeSeed()
        let profile = UITestFixtureStudyProfile(accountKind: "activeMidLevel", studyDate: studyDate)
        let expectedMidnight = Date(timeIntervalSince1970: 1_728_000_000)
        #expect(profile.calendar.startOfDay(for: studyDate) == expectedMidnight)
        #expect(profile.calendar.date(byAdding: .day, value: 1, to: expectedMidnight)
            == expectedMidnight.addingTimeInterval(86_400))

        let first = UITestFixtureAccountProjectionStore(runID: runID, seed: seed, studyProfile: profile)
        #expect(try await first.snapshot() == seed)
        let persisted = try #require(defaults.data(forKey: projectionKey))
        let reconstructedProfile = UITestFixtureStudyProfile(
            accountKind: "activeMidLevel", studyDate: studyDate
        )
        let restored = UITestFixtureAccountProjectionStore(
            runID: runID, seed: seed, studyProfile: reconstructedProfile
        )
        #expect(try await restored.snapshot() == seed)
        #expect(defaults.data(forKey: projectionKey) == persisted)

        let legacyRunID = "study-profile-nil-\(UUID().uuidString)"
        let legacySuite = "WaniKani.Fixtures.Account.\(legacyRunID)"
        let legacyDefaults = try #require(UserDefaults(suiteName: legacySuite))
        defer { legacyDefaults.removePersistentDomain(forName: legacySuite) }
        let legacyBytes = try JSONEncoder().encode(LegacyEnvelope(account: seed))
        legacyDefaults.set(legacyBytes, forKey: projectionKey)
        let legacy = UITestFixtureAccountProjectionStore(runID: legacyRunID, seed: seed)
        #expect(try await legacy.snapshot() == seed)
        #expect(legacyDefaults.data(forKey: projectionKey) == legacyBytes)
    }

    private struct LegacyEnvelope: Encodable {
        let account: HermeticFixtureAccountProjection
        let reviewStateData: Data? = nil
    }

    private func makeSeed() throws -> HermeticFixtureAccountProjection {
        let subjects = [10, 100].map { id in
            SubjectSnapshot(
                id: id, object: "radical", characters: String(id), slug: "fixture-\(id)",
                level: 4, meanings: [MeaningSnapshot(
                    meaning: "Fixture \(id)", primary: true, acceptedAnswer: true
                )], readings: []
            )
        }
        let assignments = [(10, 10, 2), (42, 100, 0)].map { id, subjectID, stage in
            AssignmentSnapshot(
                id: id, subjectID: subjectID, subjectType: .radical, srsStage: stage,
                availableAt: stage == 0 ? nil : studyDate, unlockedAt: studyDate,
                startedAt: stage == 0 ? nil : studyDate.addingTimeInterval(-86_400),
                passedAt: nil, burnedAt: nil, hidden: false
            )
        }
        return try HermeticFixtureAccountProjection(
            currentLevel: 4, subjects: subjects, assignments: assignments,
            lastFullSyncDate: studyDate.addingTimeInterval(-300)
        )
    }
}
