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
