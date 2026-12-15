import XCTest
import SwiftData
@testable import WaniKaniCore

/// Exercises the real persistence/repository path; root fixtures deliberately bypass it.
@MainActor
final class CatalogResponsivenessTests: XCTestCase {
    func testCacheInspectionDoesNotDecodeTheWholeCatalog() throws {
        let store = try makeCatalog(count: 9_000)
        let start = ContinuousClock.now
        let inspection = try store.inspectCachedAccount()
        print("PERF cache-inspection-ms=\(milliseconds(since: start)) sample=\(inspection.subjects.count)")
        XCTAssertLessThanOrEqual(inspection.subjects.count, 20,
                                 "Cache eligibility and its 20-row preview must not decode 9,000 study records")
        XCTAssertEqual(inspection.subjects.map(\.id), Array(1...20))
        XCTAssertEqual(inspection.subjectCount, 9_000)
        let policyStart = ContinuousClock.now
        let policy = try store.inspectCachedAccount(includeDisplaySubjects: false)
        print("PERF cache-policy-inspection-ms=\(milliseconds(since: policyStart))")
        XCTAssertTrue(policy.subjects.isEmpty)
        XCTAssertEqual(policy.subjectCount, inspection.subjectCount)
        let identityStart = ContinuousClock.now
        let identities = store.fetchSubjectIdentities()
        print("PERF navigation-identities-ms=\(milliseconds(since: identityStart))")
        XCTAssertEqual(Set(identities.map(\.id)), Set(1...9_000))
    }

    func testBackgroundProgressReadsOnlyCommittedCatalogAndHonorsCancellation() async throws {
        let store = try makeCatalog(count: 1)
        let subject = try XCTUnwrap(store.fetchSubject(id: 1))
        subject.slug = "uncommitted-edit"
        let snapshot = try await store.fetchProgressSnapshot(reviewStatistics: [], lastSyncDate: nil, now: .now)
        XCTAssertEqual(snapshot.subjects.first?.slug, "synthetic-1")
        XCTAssertEqual(subject.slug, "uncommitted-edit")
        XCTAssertTrue(store.context.hasChanges)
        let task = Task { try await store.fetchProgressSnapshot(reviewStatistics: [], lastSyncDate: nil, now: .now) }
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("A cancelled read must not publish a snapshot")
        } catch is CancellationError { }
        XCTAssertTrue(store.context.hasChanges)
    }

    func testFilteredCatalogReadsPreserveRichDetailsAndExcludeOtherRows() throws {
        let store = try makeCatalog(count: 61)
        XCTAssertEqual(Set(store.fetchSubjectSnapshots(level: 1).map(\.id)), [1, 61])
        let selected = store.fetchSubjectSnapshots(ids: [2, 61, 999])
        XCTAssertEqual(Set(selected.map(\.id)), [2, 61])
        XCTAssertTrue(selected.allSatisfy { $0.contextSentences.first?.en == "Synthetic example." })
        XCTAssertTrue(store.fetchSubjectSnapshots(ids: []).isEmpty)
        XCTAssertEqual(try store.inspectCachedAccount().subjectCount, 61)
        XCTAssertEqual(try store.inspectCachedAccount(includeDisplaySubjects: false).assignmentCount, 0)
    }

    func testProgressLoadingKeepsMainActorAvailable() async throws {
        let store = try makeCatalog(count: 9_000)
        let suite = "CatalogResponsivenessTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let repository = ProgressRepository(
            api: WaniKaniAPI(networkClient: CatalogStatisticsTransport(), apiToken: "synthetic"),
            persistenceManager: store,
            preferencesManager: PreferencesManager(userDefaults: defaults)
        )
        var longestGap = 0.0
        let heartbeat = Task { @MainActor in
            var previous = ContinuousClock.now
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(5))
                longestGap = max(longestGap, milliseconds(since: previous))
                previous = .now
            }
        }
        await Task.yield()
        let start = ContinuousClock.now
        let snapshot = try await repository.fetchProgress(now: Date(timeIntervalSince1970: 1_791_300_000))
        try await Task.sleep(for: .milliseconds(20))
        heartbeat.cancel()
        await heartbeat.value
        print("PERF progress-ms=\(milliseconds(since: start)) main-actor-max-gap-ms=\(longestGap)")
        XCTAssertEqual(snapshot.subjects.count, 9_000)
        XCTAssertEqual(snapshot.subjects.first?.contextSentences.first?.en, "Synthetic example.")
        XCTAssertLessThan(longestGap, 100, "Loading Progress must leave the UI actor free to switch tabs and animate the keyboard")
    }

    private func makeCatalog(count: Int) throws -> PersistenceManager {
        let store = PersistenceManager(inMemory: true)
        try store.saveUserOrThrow(.mock())
        let examples = try JSONEncoder().encode([ContextSentence(en: "Synthetic example.", ja: "例文。")])
        let components = try JSONEncoder().encode([1, 2, 3])
        let parts = try JSONEncoder().encode(["noun"])
        for id in 1...count {
            store.context.insert(PersistentSubject(
                id: id, object: "vocabulary", url: "synthetic", dataUpdatedAt: nil,
                level: (id - 1) % 60 + 1, slug: "synthetic-\(id)", documentURL: "synthetic",
                hiddenAt: nil, characters: "例", meanings: [
                    PersistentMeaning(meaning: "Example", primary: true, acceptedAnswer: true)
                ], readings: [PersistentReading(reading: "れい", primary: true, acceptedAnswer: true)],
                meaningMnemonic: "Synthetic mnemonic", contextSentencesJSON: examples,
                componentSubjectIDsJSON: components, partsOfSpeechJSON: parts
            ))
        }
        try store.save()
        return store
    }

    private func milliseconds(since start: ContinuousClock.Instant) -> Double {
        let duration = start.duration(to: .now).components
        return Double(duration.seconds) * 1_000 + Double(duration.attoseconds) / 1e15
    }
}

private struct CatalogStatisticsTransport: NetworkClient {
    func request<T: Decodable>(_ endpoint: Endpoint) async throws -> T {
        guard endpoint.path == "/review_statistics" else { throw URLError(.unsupportedURL) }
        // Give the heartbeat a known opportunity to start before local decoding begins.
        try await Task.sleep(for: .milliseconds(20))
        return try JSONDecoder().decode(T.self, from: Data(
            #"{"object":"collection","url":"synthetic","pages":{"per_page":500,"next_url":null,"previous_url":null},"total_count":0,"data_updated_at":null,"data":[]}"#.utf8
        ))
    }
}
