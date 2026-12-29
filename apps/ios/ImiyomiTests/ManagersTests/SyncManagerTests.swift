import XCTest
import SwiftData
@testable import WaniKaniCore

// Real constructors require the existing probed OS network-deny lane.
@MainActor
final class SyncManagerTests: XCTestCase {
    func test_incrementalSyncRepairsMissingLevelKanjiOnceWithoutReplacingNewerRows() async throws {
        let environment = try SyncTestEnvironment()
        defer { environment.clean() }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("LevelRepair-\(UUID())")
        defer { try? FileManager.default.removeItem(at: directory) }
        let context = OfflineReferenceSyncContext(
            store: OfflineReferenceStore(directory: directory),
            credentialScope: OfflineReferenceIdentity.digest("synthetic-token")
        )
        let user = referenceSyncUser(level: 1)
        let watermark = Date(timeIntervalSince1970: 1_700_000_000)
        let subjects = levelOneSyncSubjects()
        let persistence = environment.persistence
        // An older sync advanced past a missing kanji. The next delta is empty.
        try persistence.saveUserOrThrow(user)
        try persistence.insertSubjectsOrThrow(Array(subjects[1..<18]))
        let newer = try XCTUnwrap(persistence.fetchSubject(id: 2))
        newer.slug = "newer-local-row"
        newer.dataUpdatedAt = watermark.addingTimeInterval(60)
        try persistence.save()
        try persistence.saveAssignmentsOrThrow((1...17).map { id in
            Assignment(id: id, object: "assignment", url: "", dataUpdatedAt: nil, data: AssignmentData(
                createdAt: watermark, subjectID: id, subjectType: .kanji, srsStage: 4,
                unlockedAt: watermark, startedAt: watermark, availableAt: watermark
            ))
        })
        environment.preferences.lastSyncDate = watermark
        let before = try await persistence.fetchProgressSnapshot(
            reviewStatistics: [], lastSyncDate: watermark, now: watermark
        )
        XCTAssertEqual(before.levelUpForecast?.timing, .incompleteCatalog)
        let full = Array(subjects.reversed()) + [syncTestSubject(id: 20)]
        for expectedSaves in [3, 2] {
            let client = incrementalKanjiClient(user, full: subjectPage(full))
            let saves = environment.faults.saveCount
            try await environment.makeSync(client: client, offlineReference: context).syncEverything()
            let queries = await client.subjectQueries()
            XCTAssertEqual(queries.count, 2)
            XCTAssertNotNil(queries.first?["updated_after"])
            XCTAssertEqual(queries.last, [:])
            XCTAssertEqual(environment.faults.saveCount - saves, expectedSaves,
                           "Only user and assignment writes should recur")
            let syncedAt = try XCTUnwrap(environment.preferences.lastSyncDate)
            let fresh = try await persistence.fetchProgressSnapshot(
                reviewStatistics: [], lastSyncDate: syncedAt, now: syncedAt
            )
            XCTAssertEqual(Set(fresh.subjects.map(\.id)), Set(1...18))
            XCTAssertEqual(fresh.subjects.first { $0.id == 2 }?.slug, "newer-local-row")
            XCTAssertEqual(fresh.levelUpForecast?.required, 17)
            XCTAssertEqual(fresh.levelUpForecast?.timing, .earliest(syncedAt))
        }
    }

    func test_legacyKanjiRepairRequiresValidSourceAndSuccessfulSaveBeforePublication() async throws {
        let environment = try SyncTestEnvironment()
        defer { environment.clean() }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("RepairFailure-\(UUID())")
        defer { try? FileManager.default.removeItem(at: directory) }
        let scope = OfflineReferenceIdentity.digest("synthetic-token")
        let store = OfflineReferenceStore(directory: directory)
        let context = OfflineReferenceSyncContext(store: store, credentialScope: scope)
        let user = referenceSyncUser(level: 1)
        let watermark = Date(timeIntervalSince1970: 1_700_000_000)
        environment.preferences.lastSyncDate = watermark
        let subjects = levelOneSyncSubjects()
        try environment.persistence.insertSubjectsOrThrow(Array(subjects.dropFirst()))
        let previous = incrementalKanjiClient(user, full: subjectPage(Array(subjects.dropFirst())))
        try await environment.makeSync(client: previous, offlineReference: context).syncEverything()
        let previousDate = try XCTUnwrap(environment.preferences.lastSyncDate)
        let hash = OfflineReferenceIdentity.digest(user.id)
        let receipt = try store.authority.receipt(scope: scope, userHash: hash, at: previousDate)
        for page in [subjectPage(subjects, total: subjects.count + 1), subjectPage(subjects + [subjects[0]])] {
            do {
                try await environment.makeSync(client: incrementalKanjiClient(user, full: page), offlineReference: context)
                    .syncEverything()
                XCTFail("An invalid full traversal cannot supply a missing row")
            } catch OfflineReferenceError.invalidSubjects {}
            XCTAssertNil(environment.persistence.fetchSubject(id: 1))
        }
        environment.faults.failSaveAt = environment.faults.saveCount + 3
        do {
            let client = incrementalKanjiClient(user, full: subjectPage(subjects))
            try await environment.makeSync(client: client, offlineReference: context).syncEverything()
            XCTFail("A failed repair cannot publish or move the watermark")
        } catch SyncTestFailure.save {}
        XCTAssertFalse(environment.persistence.context.hasChanges)
        XCTAssertNil(environment.persistence.fetchSubject(id: 1))
        XCTAssertEqual(environment.preferences.lastSyncDate, previousDate)
        XCTAssertNil(environment.persistence.levelKanjiCatalog)
        XCTAssertEqual(try store.authority.receipt(scope: scope, userHash: hash, at: Date()), receipt)
    }

    func test_legacyKanjiRepairHonorsAccountEvidenceAndBothHiddenSignals() async throws {
        let environment = try SyncTestEnvironment()
        defer { environment.clean() }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("RepairAccess-\(UUID())")
        defer { try? FileManager.default.removeItem(at: directory) }
        let context = OfflineReferenceSyncContext(
            store: OfflineReferenceStore(directory: directory),
            credentialScope: OfflineReferenceIdentity.digest("synthetic-token")
        )
        let user = referenceSyncUser(level: 1)
        let watermark = Date(timeIntervalSince1970: 1_700_000_000)
        environment.preferences.lastSyncDate = watermark
        let subjects = levelOneSyncSubjects()
        let persistence = environment.persistence
        try persistence.insertSubjectsOrThrow([subjects[1]])
        let hidden = try XCTUnwrap(persistence.fetchSubject(id: 2))
        hidden.hiddenAt = watermark
        try persistence.save()
        try persistence.saveAssignmentsOrThrow([Assignment(
            id: 1, object: "assignment", url: "", dataUpdatedAt: nil,
            data: AssignmentData(createdAt: watermark, subjectID: 1, subjectType: .kanji, srsStage: 2, hidden: true)
        )])
        let changed = incrementalKanjiClient(user, full: subjectPage(subjects), finalUser: referenceSyncUser(level: 2))
        do {
            try await environment.makeSync(client: changed, offlineReference: context).syncEverything()
            XCTFail("The level changed during the reference traversal")
        } catch OfflineReferenceError.evidenceChanged {}
        XCTAssertNil(persistence.fetchSubject(id: 3))
        XCTAssertEqual(environment.preferences.lastSyncDate, watermark)

        let retry = incrementalKanjiClient(user, full: subjectPage(subjects))
        try await environment.makeSync(client: retry, offlineReference: context).syncEverything()
        XCTAssertNil(persistence.fetchSubject(id: 1))
        XCTAssertEqual(persistence.fetchSubject(id: 2)?.hiddenAt, watermark)
        XCTAssertNotNil(persistence.fetchSubject(id: 3))
        XCTAssertNil(persistence.fetchSubject(id: 19))
        let syncedAt = try XCTUnwrap(environment.preferences.lastSyncDate)
        let fresh = try await persistence.fetchProgressSnapshot(
            reviewStatistics: [], lastSyncDate: syncedAt, now: syncedAt
        )
        XCTAssertEqual(fresh.levelUpForecast?.timing, .incompleteCatalog)
    }

    func test_truncatedFirstSyncStaysUnpublishedThroughDisconnectAndRetriesInFull() async throws {
        let environment = try SyncTestEnvironment()
        defer { environment.clean() }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("FirstSync-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let scope = OfflineReferenceIdentity.digest("synthetic-token")
        let store = OfflineReferenceStore(directory: directory)
        let context = OfflineReferenceSyncContext(store: store, credentialScope: scope)
        let user = referenceSyncUser(level: 1)
        let subjects = levelOneSyncSubjects()
        let hash = OfflineReferenceIdentity.digest(user.id)
        let dashboard = DashboardRepository(
            summaryRepository: SummaryRepository(api: WaniKaniAPI(
                networkClient: ControlledSyncClient(responses: []), apiToken: "synthetic-token"
            )),
            persistenceManager: environment.persistence, preferencesManager: environment.preferences
        )
        func client(_ page: CollectionEnvelope<SubjectData>) -> ControlledSyncClient {
            ControlledSyncClient(responses: [
                referenceUserEnvelope(user), referenceResetPage([]), page, assignmentPage([]),
                referenceUserEnvelope(user), referenceResetPage([])
            ])
        }

        let partial = client(subjectPage(Array(subjects.dropFirst()), total: subjects.count))
        do {
            try await environment.makeSync(client: partial, offlineReference: context).syncEverything()
            XCTFail("A missing subject must prevent the first watermark and reference")
        } catch OfflineReferenceError.invalidSubjects {}
        XCTAssertNil(environment.preferences.lastSyncDate)
        XCTAssertThrowsError(try store.authority.receipt(scope: scope, userHash: hash, at: Date()))
        let disconnected = ControlledSyncClient(responses: [NetworkError.noConnection])
        do {
            try await environment.makeSync(client: disconnected, offlineReference: context).syncEverything()
            XCTFail("Offline retry must not promote partial rows")
        } catch NetworkError.noConnection {}
        XCTAssertNil(environment.preferences.lastSyncDate)
        XCTAssertThrowsError(try store.authority.receipt(scope: scope, userHash: hash, at: Date()))
        let incomplete = try await dashboard.fetchDashboardProgress(now: Date())
        XCTAssertNil(incomplete.requiredKanji)

        let retry = client(subjectPage(subjects))
        try await environment.makeSync(client: retry, offlineReference: context).syncEverything()
        let queries = await retry.subjectQueries()
        XCTAssertEqual(queries, [[:]], "Recovery must request the entire catalog exactly once")
        let syncedAt = try XCTUnwrap(environment.preferences.lastSyncDate)
        let receipt = try store.authority.receipt(scope: scope, userHash: hash, at: syncedAt)
        XCTAssertEqual(receipt.sourceSubjectCount, subjects.count)
        let progress = try await environment.persistence.fetchProgressSnapshot(
            reviewStatistics: [], lastSyncDate: syncedAt, now: syncedAt
        )
        let today = try await dashboard.fetchDashboardProgress(now: syncedAt)
        XCTAssertEqual(today.kanjiProgress.total, 18)
        XCTAssertEqual(today.requiredKanji, 17)
        XCTAssertEqual(today.requiredKanji, progress.levelUpForecast?.required)
        environment.preferences.lastSyncDate = syncedAt.addingTimeInterval(-60)
        let mismatched = try await dashboard.fetchDashboardProgress(now: syncedAt)
        XCTAssertNil(mismatched.requiredKanji)
    }

    func test_firstSyncWithoutReferenceAlsoRejectsIncompleteCatalog() async throws {
        let environment = try SyncTestEnvironment()
        defer { environment.clean() }
        let client = ControlledSyncClient(responses: [
            syncUserEnvelope(), subjectPage([syncTestSubject()], total: 2), assignmentPage([])
        ])
        do {
            try await environment.makeSync(client: client).syncEverything()
            XCTFail("An incomplete first sync cannot establish a watermark")
        } catch OfflineReferenceError.invalidSubjects {}
        XCTAssertNil(environment.preferences.lastSyncDate)
    }

    func test_levelForecastRequiresTheMatchingCompleteSyncRoster() async throws {
        let environment = try SyncTestEnvironment()
        defer { environment.clean() }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("Roster-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let context = OfflineReferenceSyncContext(
            store: OfflineReferenceStore(directory: directory),
            credentialScope: OfflineReferenceIdentity.digest("synthetic-token")
        )
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let user = referenceSyncUser(level: 1)
        let subjects = levelOneSyncSubjects()
        let assignments = (1...18).map { id in
            Assignment(id: id, object: "assignment", url: "", dataUpdatedAt: nil, data: AssignmentData(
                createdAt: date, subjectID: id, subjectType: .kanji, srsStage: 4,
                unlockedAt: date, startedAt: date, availableAt: date
            ))
        }
        @MainActor
        func sync(_ pages: [CollectionEnvelope<SubjectData>]) async throws -> LevelUpForecast {
            var responses: [Any] = [referenceUserEnvelope(user), referenceResetPage([])]
            if environment.preferences.lastSyncDate == nil {
                responses.append(contentsOf: pages)
                responses.append(assignmentPage(assignments))
            } else {
                responses += [subjectPage([]), assignmentPage([])]
                responses.append(contentsOf: pages)
            }
            responses += [referenceUserEnvelope(user), referenceResetPage([])]
            try await environment.makeSync(client: ControlledSyncClient(responses: responses), offlineReference: context)
                .syncEverything()
            let syncedAt = try XCTUnwrap(environment.preferences.lastSyncDate)
            let snapshot = try await environment.persistence.fetchProgressSnapshot(
                reviewStatistics: [], lastSyncDate: syncedAt, now: syncedAt
            )
            return try XCTUnwrap(snapshot.levelUpForecast)
        }

        let complete = try await sync([
            subjectPage([subjects[0]], next: 1, total: subjects.count),
            subjectPage(Array(subjects.dropFirst()), total: subjects.count)
        ])
        XCTAssertEqual(complete.required, 17)
        let syncedAt = try XCTUnwrap(environment.preferences.lastSyncDate)
        XCTAssertEqual(complete.timing, .earliest(syncedAt))
        let otherSync = try await environment.persistence.fetchProgressSnapshot(
            reviewStatistics: [], lastSyncDate: syncedAt.addingTimeInterval(-60), now: syncedAt
        )
        XCTAssertEqual(otherSync.levelUpForecast?.timing, .incompleteCatalog)
        let hash = OfflineReferenceIdentity.digest(user.id)
        let scope = context.credentialScope
        let original = try context.store.authority.receipt(scope: scope, userHash: hash, at: syncedAt)
        for pages in [
            [subjectPage([subjects[0]], next: 1, total: subjects.count + 1),
             subjectPage(Array(subjects.dropFirst()), total: subjects.count)],
            [subjectPage(subjects, total: subjects.count + 1)],
            [subjectPage([subjects[0], subjects[0]])],
            // Correct total, but page two repeats the first ID in place of another.
            [subjectPage([subjects[0]], next: 1, total: subjects.count),
             subjectPage(Array(subjects.dropLast()), total: subjects.count)]
        ] {
            do {
                _ = try await sync(pages)
                XCTFail("Incomplete or overlapping pages must not replace a good reference")
            } catch OfflineReferenceError.invalidSubjects {}
            XCTAssertEqual(environment.preferences.lastSyncDate, syncedAt)
            let retained = try context.store.authority.definitionReceipt(
                credentialScope: scope, userIdentityHash: hash, at: Date()
            )
            XCTAssertEqual(retained, original)
            let afterFailure = try await environment.persistence.fetchProgressSnapshot(
                reviewStatistics: [], lastSyncDate: syncedAt, now: syncedAt
            )
            XCTAssertEqual(afterFailure.levelUpForecast?.timing, .incompleteCatalog)
            XCTAssertNil(afterFailure.levelUpForecast?.required)
        }
        let changed = try await sync([subjectPage(Array(subjects.dropFirst()))])
        XCTAssertEqual(changed.timing, .incompleteCatalog)
        let restored = try await sync([subjectPage(subjects)])
        XCTAssertEqual(restored.required, 17)
    }

    func test_completedSyncPublishesReferenceIndependentOfLaterMutableRows() async throws {
        let environment = try SyncTestEnvironment()
        defer { environment.clean() }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "SyncReference-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OfflineReferenceStore(directory: directory)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let scope = OfflineReferenceIdentity.digest("synthetic-token")
        let user = referenceSyncUser()
        let client = ReferenceSyncClient(user: user)
        let sync = environment.makeSync(client: client,
            offlineReference: OfflineReferenceSyncContext(store: store, credentialScope: scope, now: { now }))

        try await sync.syncEverything()

        let reader: OfflineReferenceReader
        do {
            reader = try await store.open(credentialScope: scope,
                userIdentityHash: OfflineReferenceIdentity.digest(user.id), at: now)
        } catch {
            XCTFail("A completed sync must publish its immutable reference generation")
            return
        }
        XCTAssertEqual(reader.receipt.downloadedSubjectCount, 2)
        try environment.persistence.saveSubjectsOrThrow([syncTestSubject(meaning: "Mutable later row")])
        let frozen = try await reader.subject(id: 2, at: now)
        XCTAssertEqual(frozen?.primaryMeaning, "Ground")
        XCTAssertEqual(reader.receipt.completedAt, now)
    }

    func test_referenceRefreshKeepsLiveSubjectsIncrementalWithoutPersistingFullReferencePages() async throws {
        let environment = try SyncTestEnvironment()
        defer { environment.clean() }
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SyncReference-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OfflineReferenceStore(directory: directory)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let user = referenceSyncUser()
        let scope = OfflineReferenceIdentity.digest("synthetic-token")
        let context = OfflineReferenceSyncContext(store: store, credentialScope: scope, now: { now })
        try await environment.makeSync(client: ReferenceSyncClient(user: user), offlineReference: context)
            .syncEverything()
        let savesBefore = environment.faults.saveCount
        let client = IncrementalReferenceClient(user: user)

        try await environment.makeSync(client: client, offlineReference: context).syncEverything()

        let queries = await client.subjectQueries()
        XCTAssertEqual(queries.count, 3)
        XCTAssertNotNil(queries.first?["updated_after"])
        XCTAssertNil(queries.dropFirst().first?["updated_after"])
        XCTAssertEqual(
            environment.faults.saveCount - savesBefore, 2,
            "Only user and assignment commits are needed for empty subject deltas")
        let mutable = try environment.persistence.fetchCachedSubjectSnapshots(ids: [2, 3])
        XCTAssertEqual(mutable.first(where: { $0.id == 2 })?.primaryMeaning, "Ground")
        let reader = try await store.open(credentialScope: scope,
            userIdentityHash: OfflineReferenceIdentity.digest(user.id), at: now)
        let downloaded = try await reader.subject(id: 2, at: now)
        XCTAssertEqual(downloaded?.primaryMeaning, "Fresh reference")
    }

    func test_ordinaryUserPersistenceFailurePreservesPublishedReference() async throws {
        let environment = try SyncTestEnvironment()
        defer { environment.clean() }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "SyncReference-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OfflineReferenceStore(directory: directory)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let scope = OfflineReferenceIdentity.digest("synthetic-token")
        let context = OfflineReferenceSyncContext(store: store, credentialScope: scope, now: { now })
        let user = referenceSyncUser()
        try await environment.makeSync(client: ReferenceSyncClient(user: user), offlineReference: context)
            .syncEverything()
        let original = try await store.open(credentialScope: scope,
            userIdentityHash: OfflineReferenceIdentity.digest(user.id), at: now)
        environment.faults.failSaveAt = environment.faults.saveCount + 1
        do {
            try await environment.makeSync(client: ReferenceSyncClient(user: user), offlineReference: context)
                .syncEverything()
            XCTFail("Injected user save failure must not complete sync")
        } catch { /* The observed identity/access was compatible before this storage failure. */ }
        let retained: OfflineReferenceReader
        do {
            retained = try await store.open(credentialScope: scope,
                userIdentityHash: OfflineReferenceIdentity.digest(user.id), at: now)
        } catch {
            XCTFail("A compatible user-save failure must retain the previously published reference")
            return
        }
        XCTAssertEqual(retained.receipt, original.receipt)
    }

    func test_partialSyncFailuresNeverReplacePublishedReferenceBytes() async throws {
        for failureIndex in [1, 3, 5] {
            let environment = try SyncTestEnvironment()
            defer { environment.clean() }
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
                "SyncReference-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: directory) }
            let store = OfflineReferenceStore(directory: directory)
            let now = Date(timeIntervalSince1970: 1_800_000_000)
            let scope = OfflineReferenceIdentity.digest("synthetic-token")
            let context = OfflineReferenceSyncContext(store: store, credentialScope: scope, now: { now })
            let user = referenceSyncUser()
            try await environment.makeSync(client: ReferenceSyncClient(user: user), offlineReference: context)
                .syncEverything()
            let first = try await store.open(credentialScope: scope,
                userIdentityHash: OfflineReferenceIdentity.digest(user.id), at: now)
            let original = try Data(contentsOf: directory.appendingPathComponent(first.receipt.filename))
            let watermark = environment.preferences.lastSyncDate
            var responses = referenceSyncResponses(user)
            responses[2] = subjectPage([syncTestSubject(meaning: "Partly refreshed")], next: 2)
            responses[failureIndex] = NetworkError.serverError(statusCode: 503)
            do {
                try await environment.makeSync(
                    client: ControlledSyncClient(responses: responses), offlineReference: context
                )
                .syncEverything()
                XCTFail("Injected partial sync must fail")
            } catch { /* Preserve the old coherent generation, not the mutable partial rows. */ }
            let retained = try await store.open(credentialScope: scope,
                userIdentityHash: OfflineReferenceIdentity.digest(user.id), at: now)
            XCTAssertEqual(retained.receipt, first.receipt)
            XCTAssertEqual(try Data(contentsOf: directory.appendingPathComponent(first.receipt.filename)), original)
            let value = try await retained.subject(id: 2, at: now)
            XCTAssertEqual(value?.primaryMeaning, "Ground")
            XCTAssertEqual(environment.preferences.lastSyncDate, watermark)
        }
    }

    func test_truncatedFirstSyncCannotPublishDefinitionsOrSeedForecast() async throws {
        let environment = try SyncTestEnvironment()
        defer { environment.clean() }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("Truncated-\(UUID())")
        defer { try? FileManager.default.removeItem(at: directory) }
        let user = referenceSyncUser()
        let scope = OfflineReferenceIdentity.digest("synthetic-token")
        let store = OfflineReferenceStore(directory: directory)
        let context = OfflineReferenceSyncContext(store: store, credentialScope: scope)
        let client = ControlledSyncClient(responses: [
            referenceUserEnvelope(user), referenceResetPage([]),
            subjectPage([syncTestSubject()], total: 2), assignmentPage([]),
            referenceUserEnvelope(user), referenceResetPage([])
        ])
        do {
            try await environment.makeSync(client: client, offlineReference: context).syncEverything()
            XCTFail("Missing the last page cannot establish a complete sync")
        } catch OfflineReferenceError.invalidSubjects {}
        XCTAssertNil(environment.preferences.lastSyncDate)
        XCTAssertNil(environment.persistence.levelKanjiCatalog)
        do {
            _ = try await store.open(
                credentialScope: scope, userIdentityHash: OfflineReferenceIdentity.digest(user.id), at: Date()
            )
            XCTFail("Truncated catalog produced a reader")
        } catch OfflineReferenceError.unavailable {}
    }

    func test_coldOfflineLaunchWithholdsBuild5DownloadUntilCompleteRefresh() async throws {
        let environment = try SyncTestEnvironment()
        defer { environment.clean() }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("Upgrade-\(UUID())")
        defer { try? FileManager.default.removeItem(at: directory) }
        let user = referenceSyncUser()
        let scope = OfflineReferenceIdentity.digest("synthetic-token")
        let userHash = OfflineReferenceIdentity.digest(user.id)
        let store = OfflineReferenceStore(directory: directory)
        let context = OfflineReferenceSyncContext(store: store, credentialScope: scope)
        try await environment.makeSync(client: ReferenceSyncClient(user: user), offlineReference: context)
            .syncEverything()
        let original = try await store.open(credentialScope: scope, userIdentityHash: userHash, at: Date())
        let definition = try await original.subject(id: 2, at: Date())
        XCTAssertEqual(definition?.primaryMeaning, "Ground")

        // Build 5 saved the hidden delta, then restored the old publication on
        // assignment disconnect. Its receipt predates catalog verification.
        let hidden = syncTestSubject(hiddenAt: Date())
        try environment.persistence.saveSubjectsOrThrow([hidden])
        let pointer = directory.appendingPathComponent("authority-v1.json")
        var record = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: pointer)) as? [String: Any])
        var publication = try XCTUnwrap(record["publication"] as? [String: Any])
        XCTAssertNotNil(publication.removeValue(forKey: "verifiedCatalogCount"))
        record["publication"] = publication
        try JSONSerialization.data(withJSONObject: record).write(to: pointer, options: .atomic)

        @MainActor
        func coldLaunch() async throws -> OfflineReferenceStore {
            let reopened = OfflineReferenceStore(directory: directory)
            let client = ControlledSyncClient(responses: [NetworkError.noConnection])
            do {
                try await environment.makeSync(client: client, offlineReference: .init(
                    store: reopened, credentialScope: scope
                )).syncEverything()
                XCTFail("Expected an offline launch")
            } catch NetworkError.noConnection {}
            let paths = await client.paths()
            XCTAssertEqual(paths, ["/user"])
            return reopened
        }

        let legacy = try await coldLaunch()
        let beforeAdmission = try Data(contentsOf: pointer)
        XCTAssertThrowsError(try legacy.authority.definitionReceipt(
            credentialScope: scope, userIdentityHash: userHash, at: Date()
        )) { XCTAssertEqual($0 as? OfflineReferenceError, .accessDenied) }
        do {
            _ = try await legacy.open(credentialScope: scope, userIdentityHash: userHash, at: Date())
            XCTFail("Inherited definitions require a verified sync")
        } catch OfflineReferenceError.accessDenied {}
        XCTAssertEqual(try Data(contentsOf: pointer), beforeAdmission)
        XCTAssertEqual(try legacy.authority.publishedMaximumLevel(
            credentialScope: scope, userIdentityHash: userHash, at: Date()
        ), user.subscription.maxLevelGranted)

        var responses = referenceSyncResponses(user)
        responses[2] = subjectPage([hidden], next: 2, total: 2)
        responses[5] = subjectPage([hidden], next: 2, total: 2)
        let client = ControlledSyncClient(responses: responses)
        try await environment.makeSync(client: client, offlineReference: context).syncEverything()
        let verified = try await coldLaunch()
        let fresh = try await verified.open(credentialScope: scope, userIdentityHash: userHash, at: Date())
        let results = try await fresh.search(query: "Ground", at: Date())
        XCTAssertEqual(results.subjects.map(\.id), [3])
    }

    func test_failedRevocationWriteCannotRestoreOmittedDefinition() async throws {
        try await checkFailedReplacement(.revocation)
    }

    func test_repeatedRevocationWriteFailureKeepsAdmissionBlocked() async throws {
        try await checkFailedReplacement(.persistentRevocation)
    }

    func test_failedPayloadWritePreservesUnrestrictedDefinition() async throws {
        try await checkFailedReplacement(.payload)
    }

    func test_emptyReplacementCannotRestoreOmittedDefinition() async throws {
        try await checkFailedReplacement(.empty)
        try await checkFailedReplacement(.allHidden)
    }

    private enum FailedReplacement {
        case revocation, persistentRevocation, payload, empty, allHidden
    }

    private func checkFailedReplacement(_ failure: FailedReplacement) async throws {
        let environment = try SyncTestEnvironment()
        defer { environment.clean() }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("Revocation-\(UUID())")
        defer { try? FileManager.default.removeItem(at: directory) }
        let user = referenceSyncUser(level: 1)
        let scope = OfflineReferenceIdentity.digest("synthetic-token")
        let hash = OfflineReferenceIdentity.digest(user.id)
        let files = ReferenceFaultFiles(directory: directory)
        let store = OfflineReferenceStore(files: files)
        let context = OfflineReferenceSyncContext(store: store, credentialScope: scope)
        let subjects = levelOneSyncSubjects()
        environment.preferences.lastSyncDate = Date(timeIntervalSince1970: 1_700_000_000)
        let first = incrementalKanjiClient(user, full: subjectPage([subjects[1]]))
        try await environment.makeSync(client: first, offlineReference: context).syncEverything()
        let watermark = try XCTUnwrap(environment.preferences.lastSyncDate)
        let held = try await store.open(credentialScope: scope, userIdentityHash: hash, at: Date())
        let original = try await held.subject(id: 2, at: Date())
        XCTAssertNotNil(original)
        let payload = try XCTUnwrap(files.read(held.receipt.filename))

        let replacement: [SubjectData]
        var refresh = context
        switch failure {
        case .revocation:
            files.failNextWrite(containing: ".revoked")
            replacement = [subjects[0]]
        case .persistentRevocation:
            refresh = OfflineReferenceSyncContext(
                store: OfflineReferenceStore(files: FailingRevocationFiles(base: files)), credentialScope: scope
            )
            replacement = [subjects[0]]
        case .payload:
            files.failNextWrite(containing: ".reference.json")
            replacement = [subjects[1]]
        case .empty:
            replacement = []
        case .allHidden:
            replacement = [subjects[18]]
        }
        let client = incrementalKanjiClient(user, full: subjectPage(replacement))
        do {
            try await environment.makeSync(client: client, offlineReference: refresh).syncEverything()
            XCTFail("The replacement must not complete")
        } catch {
            let noVisibleIDs = failure == .empty || failure == .allHidden
            XCTAssertEqual(error as? OfflineReferenceError, noVisibleIDs ? .invalidSubjects : .storageVerificationFailed)
        }
        XCTAssertEqual(environment.preferences.lastSyncDate, watermark)
        XCTAssertEqual(try files.read(held.receipt.filename), payload)
        let reopened = OfflineReferenceStore(files: files, processIdentity: UUID())
        if failure == .payload {
            let retained = try await held.subject(id: 2, at: Date())
            XCTAssertEqual(retained, original)
            let reader = try await reopened.open(credentialScope: scope, userIdentityHash: hash, at: Date())
            XCTAssertEqual(reader.receipt, held.receipt)
            return
        }
        let refusal: OfflineReferenceError = failure == .persistentRevocation ? .busy : .unavailable
        do {
            _ = try await held.subject(id: 2, at: Date())
            XCTFail("The held reader exposed the omitted definition")
        } catch { XCTAssertEqual(error as? OfflineReferenceError, refusal) }
        for candidate in [store, reopened] {
            do {
                _ = try await candidate.open(credentialScope: scope, userIdentityHash: hash, at: Date())
                XCTFail("The omitted definition was available after reopening")
            } catch { XCTAssertEqual(error as? OfflineReferenceError, refusal) }
            XCTAssertFalse(candidate.authority.permitsLegacyPreview(credentialScope: scope, at: Date()))
        }
    }

    func test_failedKanjiRepairCannotRestoreRemovedDefinitionOrPublishReplacement() async throws {
        let environment = try SyncTestEnvironment()
        defer { environment.clean() }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("RepairRemoval-\(UUID())")
        defer { try? FileManager.default.removeItem(at: directory) }
        let user = referenceSyncUser(level: 1)
        let scope = OfflineReferenceIdentity.digest("synthetic-token")
        let hash = OfflineReferenceIdentity.digest(user.id)
        let store = OfflineReferenceStore(directory: directory)
        let context = OfflineReferenceSyncContext(store: store, credentialScope: scope)
        let subjects = levelOneSyncSubjects()
        environment.preferences.lastSyncDate = Date(timeIntervalSince1970: 1_700_000_000)
        let first = incrementalKanjiClient(user, full: subjectPage([subjects[1]]))
        try await environment.makeSync(client: first, offlineReference: context).syncEverything()
        let watermark = try XCTUnwrap(environment.preferences.lastSyncDate)
        let held = try await store.open(credentialScope: scope, userIdentityHash: hash, at: Date())
        let original = try await held.subject(id: 2, at: Date())
        XCTAssertNotNil(original)

        // The full traversal omits 2 and needs to repair 1. Fail the repair
        // after the user and assignment saves, before the new publication.
        let replacement = subjectPage([subjects[18], subjects[0]])
        environment.faults.failSaveAt = environment.faults.saveCount + 3
        do {
            let client = incrementalKanjiClient(user, full: replacement)
            try await environment.makeSync(client: client, offlineReference: context).syncEverything()
            XCTFail("Expected the repair save to fail")
        } catch SyncTestFailure.save {}
        XCTAssertEqual(environment.preferences.lastSyncDate, watermark)
        XCTAssertNil(environment.persistence.levelKanjiCatalog)
        XCTAssertNil(environment.persistence.fetchSubject(id: 1))
        do {
            _ = try await held.subject(id: 2, at: Date())
            XCTFail("The failed repair restored a removed definition")
        } catch OfflineReferenceError.unavailable {}
        do {
            _ = try await store.open(credentialScope: scope, userIdentityHash: hash, at: Date())
            XCTFail("A failed repair published a replacement")
        } catch OfflineReferenceError.unavailable {}

        let retry = incrementalKanjiClient(user, full: replacement)
        try await environment.makeSync(client: retry, offlineReference: context).syncEverything()
        let queries = await retry.subjectQueries()
        XCTAssertEqual(queries.count, 2)
        XCTAssertNotNil(queries.first?["updated_after"])
        XCTAssertEqual(queries.last, [:])
        XCTAssertNotNil(environment.persistence.fetchSubject(id: 1))
        XCTAssertNil(environment.persistence.fetchSubject(id: 19))
        let fresh = try await store.open(credentialScope: scope, userIdentityHash: hash, at: Date())
        let visible = try await fresh.subjects(ids: [1, 2, 19], at: Date())
        XCTAssertEqual(visible.map(\.id), [1])
    }

    func test_removedSubjectCannotSurviveReplacementAndLaterHiddenDelta() async throws {
        let environment = try SyncTestEnvironment()
        defer { environment.clean() }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("Removal-\(UUID())")
        defer { try? FileManager.default.removeItem(at: directory) }
        let user = referenceSyncUser()
        let scope = OfflineReferenceIdentity.digest("synthetic-token")
        let userHash = OfflineReferenceIdentity.digest(user.id)
        let store = OfflineReferenceStore(directory: directory)
        let context = OfflineReferenceSyncContext(store: store, credentialScope: scope)
        try await environment.makeSync(client: ReferenceSyncClient(user: user), offlineReference: context)
            .syncEverything()
        let first = try await store.open(credentialScope: scope, userIdentityHash: userHash, at: Date())
        let initial = try await first.searchPage(query: "Ground", at: Date())
        XCTAssertEqual(initial.subjects.map(\.id), [2, 3])

        // A replacement with the same count drops item 2 without a hidden row.
        let replacement = ControlledSyncClient(responses: [
            referenceUserEnvelope(user), referenceResetPage([]), subjectPage([]), assignmentPage([]),
            subjectPage([syncTestSubject(id: 3), syncTestSubject(id: 4)]),
            referenceUserEnvelope(user), referenceResetPage([])
        ])
        try await environment.makeSync(client: replacement, offlineReference: context).syncEverything()
        let second = try await store.open(credentialScope: scope, userIdentityHash: userHash, at: Date())
        do {
            _ = try await first.subject(id: 2, at: Date())
            XCTFail("A removed item remained visible in a pinned reader")
        } catch OfflineReferenceError.accountChanged {}

        let client = ControlledSyncClient(responses: [
            referenceUserEnvelope(user), referenceResetPage([]),
            subjectPage([syncTestSubject(hiddenAt: Date())]), NetworkError.noConnection
        ])
        do {
            try await environment.makeSync(client: client, offlineReference: context).syncEverything()
            XCTFail("Expected an assignment disconnect")
        } catch NetworkError.noConnection {}
        do {
            _ = try await first.searchPage(query: "Ground", at: Date())
            XCTFail("Keeping the unaffected replacement revived the first reader")
        } catch OfflineReferenceError.accountChanged {}
        let retained = try await OfflineReferenceStore(directory: directory).open(
            credentialScope: scope, userIdentityHash: userHash, at: Date()
        )
        XCTAssertEqual(retained.receipt, second.receipt)
        let visible = try await second.subjects(ids: [2, 3, 4], at: Date())
        XCTAssertEqual(visible.map(\.id), [3, 4])
    }

    func test_hiddenSubjectBeforeAssignmentDisconnectRevokesHeldAndReopenedReaders() async throws {
        let environment = try SyncTestEnvironment()
        defer { environment.clean() }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("SyncReference-\(UUID())")
        defer { try? FileManager.default.removeItem(at: directory) }
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let user = referenceSyncUser()
        let scope = OfflineReferenceIdentity.digest("synthetic-token")
        let userHash = OfflineReferenceIdentity.digest(user.id)
        let store = OfflineReferenceStore(directory: directory)
        let context = OfflineReferenceSyncContext(store: store, credentialScope: scope, now: { now })
        try await environment.makeSync(client: ReferenceSyncClient(user: user), offlineReference: context)
            .syncEverything()
        let held = try await store.open(credentialScope: scope, userIdentityHash: userHash, at: now)
        let original = try await held.subject(id: 2, at: now)
        XCTAssertEqual(original?.primaryMeaning, "Ground")
        let watermark = environment.preferences.lastSyncDate
        let hidden = syncTestSubject(hiddenAt: now)
        let client = ControlledSyncClient(responses: [
            referenceUserEnvelope(user), referenceResetPage([]), subjectPage([hidden]), NetworkError.noConnection
        ])
        do {
            try await environment.makeSync(client: client, offlineReference: context).syncEverything()
            XCTFail("Expected an assignment disconnect")
        } catch { XCTAssertEqual(error as? NetworkError, .noConnection) }
        let paths = await client.paths()
        XCTAssertEqual(paths, ["/user", "/resets", "/subjects", "/assignments"])
        XCTAssertEqual(environment.preferences.lastSyncDate, watermark)
        let freshContext = ModelContext(environment.persistence.container)
        let saved = try freshContext.fetch(FetchDescriptor<PersistentSubject>())
        XCTAssertEqual(saved.first(where: { $0.id == 2 })?.hiddenAt, now)
        let reopened = OfflineReferenceStore(directory: directory)
        XCTAssertFalse(reopened.authority.permitsLegacyPreview(credentialScope: scope, at: now))
        do {
            _ = try await reopened.open(credentialScope: scope, userIdentityHash: userHash, at: now)
            XCTFail("Reopening restored the hidden definition")
        } catch { XCTAssertEqual(error as? OfflineReferenceError, .unavailable) }
        do {
            _ = try await held.searchPage(query: "Ground", at: now)
            XCTFail("A held reader still allowed search")
        } catch { XCTAssertEqual(error as? OfflineReferenceError, .unavailable) }

        var recovery = referenceSyncResponses(user)
        recovery[2] = subjectPage([hidden], next: 2, total: 2)
        recovery[5] = subjectPage([hidden], next: 2, total: 2)
        try await environment.makeSync(client: ControlledSyncClient(responses: recovery), offlineReference: context)
            .syncEverything()
        let fresh = try await reopened.open(credentialScope: scope, userIdentityHash: userHash, at: now)
        let results = try await fresh.search(query: "Ground", at: now)
        XCTAssertEqual(results.subjects.map(\.id), [3])
        do {
            _ = try await held.subject(id: 2, at: now)
            XCTFail("Publishing a safe replacement revived the old reader")
        } catch { XCTAssertEqual(error as? OfflineReferenceError, .accountChanged) }
    }

    func test_successfulRefreshRetiresReaderContainingNewlyHiddenSubject() async throws {
        let environment = try SyncTestEnvironment()
        defer { environment.clean() }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("SyncReference-\(UUID())")
        defer { try? FileManager.default.removeItem(at: directory) }
        let user = referenceSyncUser()
        let scope = OfflineReferenceIdentity.digest("synthetic-token")
        let userHash = OfflineReferenceIdentity.digest(user.id)
        let store = OfflineReferenceStore(directory: directory)
        let context = OfflineReferenceSyncContext(store: store, credentialScope: scope)
        try await environment.makeSync(client: ReferenceSyncClient(user: user), offlineReference: context)
            .syncEverything()
        let held = try await store.open(credentialScope: scope, userIdentityHash: userHash, at: Date())
        var responses = referenceSyncResponses(user)
        responses[5] = subjectPage([syncTestSubject(hiddenAt: Date())], next: 2, total: 2)
        try await environment.makeSync(client: ControlledSyncClient(responses: responses), offlineReference: context)
            .syncEverything()
        let fresh = try await store.open(credentialScope: scope, userIdentityHash: userHash, at: Date())
        let visible = try await fresh.subjects(ids: [2, 3], at: Date())
        XCTAssertEqual(visible.map(\.id), [3])
        do {
            _ = try await held.search(query: "Ground", at: Date())
            XCTFail("A previously opened reader exposed an item hidden by the refresh")
        } catch { XCTAssertEqual(error as? OfflineReferenceError, .accountChanged) }

        // A later full traversal contradicting the incremental restriction
        // must neither republish item 3 nor keep the last reader alive.
        responses[3] = subjectPage([syncTestSubject(id: 3, hiddenAt: Date())], total: 2)
        do {
            let client = ControlledSyncClient(responses: responses)
            try await environment.makeSync(client: client, offlineReference: context).syncEverything()
            XCTFail("Conflicting visibility was published")
        } catch { XCTAssertEqual(error as? OfflineReferenceError, .evidenceChanged) }
        do {
            _ = try await fresh.subject(id: 3, at: Date())
            XCTFail("The old definition survived conflicting visibility")
        } catch { XCTAssertEqual(error as? OfflineReferenceError, .unavailable) }
    }

    func test_partialSubjectPagesOnlyRevokeDownloadsContainingRestrictedIDs() async throws {
        for (page, subject, affected) in [
            (2, syncTestSubject(level: 4), true),
            (5, syncTestSubject(hiddenAt: Date()), true),
            (5, syncTestSubject(id: 99, hiddenAt: Date()), false)
        ] {
            let environment = try SyncTestEnvironment()
            defer { environment.clean() }
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("SyncReference-\(UUID())")
            defer { try? FileManager.default.removeItem(at: directory) }
            let user = referenceSyncUser()
            let scope = OfflineReferenceIdentity.digest("synthetic-token")
            let store = OfflineReferenceStore(directory: directory)
            let context = OfflineReferenceSyncContext(store: store, credentialScope: scope)
            try await environment.makeSync(client: ReferenceSyncClient(user: user), offlineReference: context)
                .syncEverything()
            let held = try await store.open(credentialScope: scope,
                userIdentityHash: OfflineReferenceIdentity.digest(user.id), at: Date())
            var responses = referenceSyncResponses(user)
            responses[page] = subjectPage([subject], next: 2, total: 2)
            responses[page + 1] = NetworkError.noConnection
            do {
                let client = ControlledSyncClient(responses: responses)
                try await environment.makeSync(client: client, offlineReference: context).syncEverything()
                XCTFail("Expected the second page to disconnect")
            } catch { XCTAssertEqual(error as? NetworkError, .noConnection) }
            if affected {
                do {
                    _ = try await held.subjects(ids: [2], at: Date())
                    XCTFail("Partial subject traversal restored a restricted item")
                } catch { XCTAssertEqual(error as? OfflineReferenceError, .unavailable) }
            } else {
                let subject = try await held.subject(id: 2, at: Date())
                XCTAssertEqual(subject?.primaryMeaning, "Ground")
            }
        }
    }

    func test_confirmedSameLevelResetBeforeLaterPageFailureDeniesReferenceAcrossRelaunch() async throws {
        let environment = try SyncTestEnvironment()
        defer { environment.clean() }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "SyncReference-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OfflineReferenceStore(directory: directory)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let scope = OfflineReferenceIdentity.digest("synthetic-token")
        let context = OfflineReferenceSyncContext(store: store, credentialScope: scope, now: { now })
        let user = referenceSyncUser()
        try await environment.makeSync(client: ReferenceSyncClient(user: user), offlineReference: context)
            .syncEverything()
        let first = try await store.open(credentialScope: scope,
            userIdentityHash: OfflineReferenceIdentity.digest(user.id), at: now)
        let reset = AccountReset(id: 10, object: "reset", data: .init(
            createdAt: now, originalLevel: user.level, targetLevel: user.level, confirmedAt: now))
        let client = ControlledSyncClient(responses: [referenceUserEnvelope(user),
            referenceResetPage([reset], next: "https://api.wanikani.com/v2/resets?page_after_id=10"),
            NetworkError.serverError(statusCode: 503)])
        do {
            try await environment.makeSync(client: client, offlineReference: context).syncEverything()
            XCTFail("Incomplete reset scan must fail")
        } catch { /* Confirmation was persisted before the failing next page. */ }
        let reconstructed = OfflineReferenceStore(directory: directory)
        do {
            _ = try await reconstructed.open(credentialScope: scope,
                userIdentityHash: OfflineReferenceIdentity.digest(user.id), at: now)
            XCTFail("A later reset-page failure must not restore the old permit")
        } catch { /* Durable refusal survives reconstruction. */ }
        XCTAssertFalse(reconstructed.authority.permitsLegacyPreview(credentialScope: scope, at: now))
        XCTAssertTrue(
            FileManager.default.fileExists(atPath: directory.appendingPathComponent(first.receipt.filename).path))
    }

    func test_restrictionObservationOutranksFailedUserPersistence() async throws {
        let environment = try SyncTestEnvironment()
        defer { environment.clean() }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "SyncReference-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OfflineReferenceStore(directory: directory)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let scope = OfflineReferenceIdentity.digest("synthetic-token")
        let context = OfflineReferenceSyncContext(store: store, credentialScope: scope, now: { now })
        let user = referenceSyncUser()
        try await environment.makeSync(client: ReferenceSyncClient(user: user), offlineReference: context)
            .syncEverything()
        environment.faults.failSaveAt = environment.faults.saveCount + 1
        let restricted = User(id: user.id, username: user.username, level: user.level, profileURL: user.profileURL,
            startedAt: user.startedAt, subscription: Subscription(active: false, type: .free, maxLevelGranted: 2),
            preferences: user.preferences)
        do {
            try await environment.makeSync(client: ReferenceSyncClient(user: restricted), offlineReference: context)
                .syncEverything()
            XCTFail("Injected user persistence failure must fail")
        } catch { /* The lower grant must already deny the previous generation. */ }
        XCTAssertFalse(store.authority.permitsLegacyPreview(credentialScope: scope, at: now))
    }

    func test_heldOldAccountSyncCannotReplaceNewAccountsPublishedGeneration() async throws {
        let old = try SyncTestEnvironment()
        let replacement = try SyncTestEnvironment()
        defer { old.clean(); replacement.clean() }
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SyncReference-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OfflineReferenceStore(directory: directory)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let user = referenceSyncUser()
        let oldScope = OfflineReferenceIdentity.digest("synthetic-token")
        let oldContext = OfflineReferenceSyncContext(store: store, credentialScope: oldScope, now: { now })
        let held = ControlledSyncClient(responses: referenceSyncResponses(user), holdAt: 2)
        let oldSync = old.makeSync(client: held, offlineReference: oldContext)
        let task = Task { try await oldSync.syncEverything() }
        await held.waitUntilHeld()
        old.account.revision += 1
        let newScope = OfflineReferenceIdentity.digest("replacement-token")
        let newContext = OfflineReferenceSyncContext(store: store, credentialScope: newScope, now: { now })
        do {
            let api = WaniKaniAPI(networkClient: ReferenceSyncClient(user: user), apiToken: "replacement-token")
            try await replacement.makeSync(api: api, offlineReference: newContext).syncEverything()
        } catch {
            await held.release()
            _ = try? await task.value
            throw error
        }
        let reader = try await store.open(credentialScope: newScope,
            userIdentityHash: OfflineReferenceIdentity.digest(user.id), at: now)
        await held.release()
        do {
            try await task.value
            XCTFail("Retired sync must not finish")
        } catch { XCTAssertEqual(error as? SyncManagerError, .accountChanged) }
        let reopened = try await store.open(credentialScope: newScope,
            userIdentityHash: OfflineReferenceIdentity.digest(user.id), at: now)
        XCTAssertEqual(reopened.receipt, reader.receipt)
        XCTAssertFalse(store.authority.permitsLegacyPreview(credentialScope: oldScope, at: now))
    }

    func test_referenceArmFailureMakesNoAuthenticatedRequest() async throws {
        let environment = try SyncTestEnvironment()
        defer { environment.clean() }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "SyncReference-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        try Data("not a directory".utf8).write(to: directory)
        let client = ControlledSyncClient(responses: referenceSyncResponses(referenceSyncUser()))
        let context = OfflineReferenceSyncContext(store: OfflineReferenceStore(directory: directory),
            credentialScope: OfflineReferenceIdentity.digest("synthetic-token"))
        do {
            try await environment.makeSync(client: client, offlineReference: context).syncEverything()
            XCTFail("Failed durable arming must stop before transport")
        } catch { /* Refusal precedes any authenticated read. */ }
        let paths = await client.paths()
        XCTAssertTrue(paths.isEmpty)
        XCTAssertEqual(environment.faults.saveCount, 0)
    }

    func test_cancelledUserResponseCannotRepopulateStore() async throws {
        let persistence = PersistenceManager(inMemory: true)
        persistence.context.autosaveEnabled = false
        let client = HeldSyncUserClient(user: .mock())
        let suite = "SyncManagerTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let sync = SyncManager(
            api: WaniKaniAPI(networkClient: client, apiToken: "synthetic-token"),
            persistence: persistence,
            preferences: PreferencesManager(userDefaults: defaults),
            isCurrentAccount: { true }
        )
        let task = Task { try await sync.syncUser() }
        await client.waitUntilRequested()
        task.cancel()
        await client.release()

        do {
            try await task.value
            XCTFail("Cancelled sync must reject a response even when transport ignores cancellation")
        } catch is CancellationError {
            // The cancellation fence, rather than transport cooperation, rejects it.
        }
        let fresh = ModelContext(persistence.container)
        XCTAssertEqual(try fresh.fetchCount(FetchDescriptor<PersistentUser>()), 0)
    }

    func test_emptyFullSubjectSyncCommitsCatalogDeletion() async throws {
        let persistence = PersistenceManager(inMemory: true)
        persistence.context.autosaveEnabled = false
        persistence.context.insert(PersistentSubject(from: syncTestSubject()))
        try persistence.save()
        let client = RepositoryReadMockClient()
        client.responses = [CollectionEnvelope<SubjectData>(
            object: "collection", url: "https://api.wanikani.com/v2/subjects",
            pages: CollectionPage(perPage: 1000, nextURL: nil, previousURL: nil),
            totalCount: 0, dataUpdatedAt: nil, data: []
        )]
        let suite = "SyncManagerTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let sync = SyncManager(
            api: WaniKaniAPI(networkClient: client, apiToken: "synthetic-token"),
            persistence: persistence,
            preferences: PreferencesManager(userDefaults: defaults),
            isCurrentAccount: { true }
        )

        try await sync.syncSubjects()

        let fresh = ModelContext(persistence.container)
        XCTAssertEqual(try fresh.fetchCount(FetchDescriptor<PersistentSubject>()), 0)
        XCTAssertEqual(try fresh.fetchCount(FetchDescriptor<PersistentMeaning>()), 0)
        XCTAssertFalse(persistence.context.hasChanges, "Empty replacement must commit its deletion")
    }

    func test_fullSyncPopulatesRealLessonQueueAndCommitsWatermarkLast() async throws {
        let environment = try SyncTestEnvironment()
        defer { environment.clean() }
        let client = ControlledSyncClient(responses: fullSyncResponses())
        let api = WaniKaniAPI(networkClient: client, apiToken: "synthetic-token")
        let sync = environment.makeSync(api: api)
        var progress: [String] = []

        try await sync.syncEverything { progress.append(syncProgressName($0)) }

        XCTAssertNotNil(environment.preferences.lastSyncDate)
        XCTAssertEqual(progress, [
            "starting", "user", "subjects:0", "subjects:0", "subjects:1", "subjects:2",
            "assignments:0", "assignments:0", "assignments:6", "completed"
        ])
        let capturedRevision = environment.account.revision
        let repository = LessonSessionRepository(
            persistenceManager: environment.persistence,
            subjectRepository: SubjectRepository(
                persistenceManager: environment.persistence, api: api,
                isCurrentAccount: { [weak account = environment.account] in account?.revision == capturedRevision }
            ),
            api: api, preferencesManager: environment.preferences,
            assignmentStartCoordinator: LessonAssignmentStartCoordinator(),
            assignmentStartAccountScope: "synthetic-account"
        )
        let queue = try await repository.fetchAvailableLessonQueue()
        XCTAssertEqual(Set(queue.map(\.assignmentID)), [1, 3])
        XCTAssertEqual(Set(queue.map(\.subject.id)), [2, 3])
        let paths = await client.paths()
        XCTAssertEqual(paths, ["/user", "/subjects", "/subjects", "/assignments"])
        XCTAssertEqual(environment.faults.saveCount, 4)
    }

    func test_lateResponsesAcrossEachPhaseCannotOverwriteReplacementAccount() async throws {
        for heldIndex in [0, 2, 3] {
            let environment = try SyncTestEnvironment()
            defer { environment.clean() }
            let client = ControlledSyncClient(responses: fullSyncResponses(), holdAt: heldIndex)
            let sync = environment.makeSync(client: client)
            var progress: [String] = []
            let task = Task { try await sync.syncEverything { progress.append(syncProgressName($0)) } }
            await client.waitUntilHeld()
            let releasedGate = await client.takeRelease()
            let continuation = try XCTUnwrap(releasedGate)

            // Resume transport while this MainActor turn still owns cleanup. Any
            // queued write must check the captured revision after the handoff.
            continuation.resume()
            environment.account.revision += 1
            try environment.persistence.clearAccountData()
            try environment.persistence.saveUserOrThrow(.mock(id: "replacement"))
            try environment.persistence.saveSubjectsOrThrow([syncTestSubject(id: 90, meaning: "Replacement")])
            try environment.persistence.saveAssignmentsOrThrow([syncTestAssignment(id: 91, subjectID: 90)])
            let replacementDate = Date(timeIntervalSince1970: 1_800_000_000)
            environment.preferences.lastSyncDate = replacementDate
            let progressAtClear = progress

            do {
                try await task.value
                XCTFail("Old generation must fail at phase \(heldIndex)")
            } catch {
                XCTAssertEqual(error as? SyncManagerError, .accountChanged)
            }

            let fresh = ModelContext(environment.persistence.container)
            XCTAssertEqual(try fresh.fetch(FetchDescriptor<PersistentUser>()).map(\.id), ["replacement"])
            XCTAssertEqual(try fresh.fetch(FetchDescriptor<PersistentSubject>()).map(\.id), [90])
            XCTAssertEqual(try fresh.fetch(FetchDescriptor<PersistentAssignment>()).map(\.id), [91])
            XCTAssertEqual(environment.preferences.lastSyncDate, replacementDate)
            XCTAssertEqual(progress, progressAtClear)
        }
    }

    func test_dirtyContextDuringEachPhasePreservesPendingWorkAndCannotComplete() async throws {
        for heldIndex in [0, 1, 3] {
            let environment = try SyncTestEnvironment()
            defer { environment.clean() }
            let client = ControlledSyncClient(responses: fullSyncResponses(), holdAt: heldIndex)
            let sync = environment.makeSync(client: client)
            var progress: [String] = []
            let task = Task { try await sync.syncEverything { progress.append(syncProgressName($0)) } }
            await client.waitUntilHeld()
            let pending = PersistentMeaning(meaning: "Pending", primary: false, acceptedAnswer: true)
            environment.persistence.context.insert(pending)
            let savesBefore = environment.faults.saveCount
            let progressBefore = progress
            await client.release()

            do {
                try await task.value
                XCTFail("Dirty write must fail")
            } catch {
                XCTAssertEqual(error as? ReviewAnswerPersistenceError, .dirtyPersistenceContext)
            }

            XCTAssertEqual(environment.faults.saveCount, savesBefore)
            XCTAssertTrue(environment.persistence.context.hasChanges)
            XCTAssertEqual(pending.meaning, "Pending")
            XCTAssertNil(environment.preferences.lastSyncDate)
            XCTAssertEqual(progress.dropLast(), progressBefore[...])
            XCTAssertEqual(progress.last, "failed")
            let fresh = ModelContext(environment.persistence.container)
            XCTAssertFalse(try fresh.fetch(FetchDescriptor<PersistentMeaning>()).contains { $0.meaning == "Pending" })
            try environment.persistence.save()
            XCTAssertTrue(try ModelContext(environment.persistence.container).fetch(FetchDescriptor<PersistentMeaning>()).contains { $0.meaning == "Pending" })
        }
    }

    func test_requiredSaveFailureStopsSuccessAtEveryPhase() async throws {
        for failedSave in 1...4 {
            let environment = try SyncTestEnvironment()
            defer { environment.clean() }
            environment.faults.failSaveAt = failedSave
            let client = ControlledSyncClient(responses: fullSyncResponses())
            let sync = environment.makeSync(client: client)
            var progress: [String] = []

            do {
                try await sync.syncEverything { progress.append(syncProgressName($0)) }
                XCTFail("Required save \(failedSave) must fail")
            } catch {
                XCTAssertEqual(error as? SyncTestFailure, .save)
            }

            XCTAssertEqual(environment.faults.saveCount, failedSave)
            XCTAssertNil(environment.preferences.lastSyncDate)
            XCTAssertFalse(progress.contains("completed"))
            XCTAssertEqual(progress.last, "failed")
            XCTAssertFalse(environment.persistence.context.hasChanges)
            let fresh = ModelContext(environment.persistence.container)
            XCTAssertEqual(try fresh.fetchCount(FetchDescriptor<PersistentUser>()), failedSave == 1 ? 0 : 1)
            XCTAssertEqual(try fresh.fetchCount(FetchDescriptor<PersistentSubject>()), max(0, failedSave - 2))
            XCTAssertEqual(try fresh.fetchCount(FetchDescriptor<PersistentAssignment>()), 0)
            if failedSave < 4 {
                let paths = await client.paths()
                XCTAssertFalse(paths.contains("/assignments"))
            }
        }
    }

    func test_failedPageSuppressesLaterPageWritesAndOutranksLaterTransportError() async throws {
        for endsWithTransportFailure in [false, true] {
            let environment = try SyncTestEnvironment()
            defer { environment.clean() }
            environment.faults.failSaveAt = 3
            var responses: [Any] = [
                syncUserEnvelope(), subjectPage([syncTestSubject()], next: 2),
                subjectPage([syncTestSubject(id: 3)], next: 3)
            ]
            if endsWithTransportFailure {
                responses.append(SyncTestFailure.transport)
            } else {
                responses.append(subjectPage([syncTestSubject(id: 4)]))
            }
            let client = ControlledSyncClient(responses: responses)
            var progress: [String] = []

            do {
                try await environment.makeSync(client: client).syncEverything { progress.append(syncProgressName($0)) }
                XCTFail("Page save must fail")
            } catch {
                XCTAssertEqual(error as? SyncTestFailure, .save)
            }

            XCTAssertEqual(environment.faults.saveCount, 3)
            XCTAssertEqual(try ModelContext(environment.persistence.container).fetch(FetchDescriptor<PersistentSubject>()).map(\.id), [2])
            XCTAssertFalse(progress.contains("subjects:2"))
            XCTAssertFalse(progress.contains("subjects:3"))
            XCTAssertFalse(progress.contains("completed"))
            XCTAssertNil(environment.preferences.lastSyncDate)
            let paths = await client.paths()
            XCTAssertEqual(paths, ["/user", "/subjects", "/subjects", "/subjects"])
        }
    }

    func test_invalidOwnerPreventsRequestsAndProgress() async throws {
        let environment = try SyncTestEnvironment()
        defer { environment.clean() }
        let client = ControlledSyncClient(responses: fullSyncResponses())
        let sync = environment.makeSync(client: client)
        environment.account.revision += 1
        var progress: [String] = []
        do {
            try await sync.syncEverything { progress.append(syncProgressName($0)) }
            XCTFail("Invalid owner must be rejected before transport")
        } catch {
            XCTAssertEqual(error as? SyncManagerError, .accountChanged)
        }
        let paths = await client.paths()
        XCTAssertTrue(paths.isEmpty)
        XCTAssertTrue(progress.isEmpty)
        XCTAssertEqual(environment.faults.saveCount, 0)
    }

    func test_revocationOutranksRetainedPageFailureWithoutStaleFailureProgress() async throws {
        let environment = try SyncTestEnvironment()
        defer { environment.clean() }
        environment.faults.failSaveAt = 2
        let client = ControlledSyncClient(responses: fullSyncResponses(), holdAt: 2)
        let sync = environment.makeSync(client: client)
        var progress: [String] = []
        let task = Task { try await sync.syncEverything { progress.append(syncProgressName($0)) } }
        await client.waitUntilHeld()
        XCTAssertEqual(environment.faults.saveCount, 2)
        environment.account.revision += 1
        let progressAtInvalidation = progress
        await client.release()
        do {
            try await task.value
            XCTFail("Invalidated page operation must fail")
        } catch {
            XCTAssertEqual(error as? SyncManagerError, .accountChanged)
        }
        XCTAssertEqual(progress, progressAtInvalidation)
        XCTAssertNil(environment.preferences.lastSyncDate)
    }

    func test_pageFailureStateDoesNotLeakIntoNextInvocation() async throws {
        let environment = try SyncTestEnvironment()
        defer { environment.clean() }
        environment.faults.failSaveAt = 1
        let client = ControlledSyncClient(responses: [
            subjectPage([syncTestSubject()]), subjectPage([syncTestSubject(id: 3)])
        ])
        let sync = environment.makeSync(client: client)
        do {
            try await sync.syncSubjects()
            XCTFail("First invocation must report its save failure")
        } catch {
            XCTAssertEqual(error as? SyncTestFailure, .save)
        }
        environment.faults.failSaveAt = nil
        try await sync.syncSubjects()
        XCTAssertEqual(try ModelContext(environment.persistence.container).fetch(FetchDescriptor<PersistentSubject>()).map(\.id), [3])
    }

    func test_assignmentLookupFailureCannotAdvanceSyncWatermark() async throws {
        let environment = try SyncTestEnvironment()
        defer { environment.clean() }
        environment.faults.failLookupAt = 2
        let client = ControlledSyncClient(responses: fullSyncResponses())
        var progress: [String] = []
        do {
            try await environment.makeSync(client: client).syncEverything { progress.append(syncProgressName($0)) }
            XCTFail("Assignment lookup must fail")
        } catch {
            XCTAssertEqual(error as? SyncTestFailure, .lookup)
        }
        XCTAssertEqual(environment.faults.saveCount, 3)
        XCTAssertNil(environment.preferences.lastSyncDate)
        XCTAssertFalse(progress.contains("assignments:6"))
        XCTAssertFalse(progress.contains("completed"))
        XCTAssertEqual(try ModelContext(environment.persistence.container).fetchCount(FetchDescriptor<PersistentAssignment>()), 0)
    }

    func test_emptyFullSyncCommitsDeletionBeforeCompletionAndRollsBackOnSaveFailure() async throws {
        for failReplacement in [false, true] {
            let environment = try SyncTestEnvironment()
            defer { environment.clean() }
            try environment.persistence.saveSubjectsOrThrow([syncTestSubject()])
            if failReplacement { environment.faults.failSaveAt = 3 }
            let client = ControlledSyncClient(responses: [
                syncUserEnvelope(), subjectPage([]), assignmentPage([])
            ])
            var progress: [String] = []
            do {
                try await environment.makeSync(client: client).syncEverything { progress.append(syncProgressName($0)) }
                XCTAssertFalse(failReplacement)
            } catch {
                XCTAssertTrue(failReplacement)
                XCTAssertEqual(error as? SyncTestFailure, .save)
            }
            let fresh = ModelContext(environment.persistence.container)
            XCTAssertEqual(try fresh.fetchCount(FetchDescriptor<PersistentSubject>()), failReplacement ? 1 : 0)
            XCTAssertEqual(try fresh.fetchCount(FetchDescriptor<PersistentMeaning>()), failReplacement ? 1 : 0)
            XCTAssertEqual(progress.contains("completed"), !failReplacement)
            XCTAssertEqual(environment.preferences.lastSyncDate != nil, !failReplacement)
        }
    }


    func test_revocationAfterAssignmentSavePreservesReplacementWatermark() async throws {
        let environment = try SyncTestEnvironment()
        defer { environment.clean() }
        let client = ControlledSyncClient(responses: fullSyncResponses())
        let sync = environment.makeSync(client: client)
        let replacementDate = Date(timeIntervalSince1970: 1_800_000_000)
        var progress: [String] = []

        do {
            try await sync.syncEverything { event in
                progress.append(syncProgressName(event))
                if case .syncingAssignments(6) = event {
                    environment.account.revision += 1
                    environment.preferences.lastSyncDate = replacementDate
                }
            }
            XCTFail("Revocation after assignment save must reject final metadata and completion")
        } catch {
            XCTAssertEqual(error as? SyncManagerError, .accountChanged)
        }

        XCTAssertEqual(environment.faults.saveCount, 4)
        XCTAssertEqual(try ModelContext(environment.persistence.container).fetchCount(FetchDescriptor<PersistentAssignment>()), 6)
        XCTAssertEqual(progress.filter { $0 == "assignments:6" }.count, 1)
        XCTAssertEqual(progress.last, "assignments:6")
        XCTAssertFalse(progress.contains("completed"))
        XCTAssertFalse(progress.contains("failed"))
        XCTAssertEqual(environment.preferences.lastSyncDate, replacementDate)
    }

    func test_incrementalSubjectsPreserveUnchangedCatalogRows() async throws {
        let environment = try SyncTestEnvironment()
        defer { environment.clean() }
        try environment.persistence.saveSubjectsOrThrow([syncTestSubject(), syncTestSubject(id: 3)])
        let watermark = Date(timeIntervalSince1970: 1_700_000_000)
        environment.preferences.lastSyncDate = watermark
        let client = ControlledSyncClient(responses: [subjectPage([syncTestSubject(meaning: "Updated")])])
        try await environment.makeSync(client: client).syncSubjects(updatedAfter: watermark)
        let fresh = ModelContext(environment.persistence.container)
        XCTAssertEqual(Set(try fresh.fetch(FetchDescriptor<PersistentSubject>()).map(\.id)), [2, 3])
        XCTAssertEqual(Set(try fresh.fetch(FetchDescriptor<PersistentMeaning>()).map(\.meaning)), ["Updated", "Ground"])
        XCTAssertEqual(environment.preferences.lastSyncDate, watermark)
    }

    func test_releasedAccountOwnerRejectsSyncBeforeTransport() async throws {
        let environment = try SyncTestEnvironment()
        defer { environment.clean() }
        var owner: SyncTestAccount? = SyncTestAccount()
        let capturedRevision = try XCTUnwrap(owner).revision
        let client = ControlledSyncClient(responses: fullSyncResponses())
        let sync = SyncManager(
            api: WaniKaniAPI(networkClient: client, apiToken: "synthetic-token"),
            persistence: environment.persistence, preferences: environment.preferences,
            isCurrentAccount: { [weak owner] in owner?.revision == capturedRevision }
        )
        owner = nil
        do {
            try await sync.syncEverything()
            XCTFail("A released owner cannot authorize sync")
        } catch {
            XCTAssertEqual(error as? SyncManagerError, .accountChanged)
        }
        let paths = await client.paths()
        XCTAssertTrue(paths.isEmpty)
        XCTAssertEqual(environment.faults.saveCount, 0)
    }

}

// All mutable gate state is actor-owned. Requests deliberately ignore cancellation.
private actor HeldSyncUserClient: NetworkClient {
    let user: User
    private var requested = false
    private var requestObserver: CheckedContinuation<Void, Never>?
    private var responseGate: CheckedContinuation<Void, Never>?

    init(user: User) { self.user = user }

    func request<T: Decodable>(_ endpoint: Endpoint) async throws -> T {
        requested = true
        requestObserver?.resume()
        requestObserver = nil
        await withCheckedContinuation { responseGate = $0 }
        let envelope = ResourceEnvelope(
            object: "user", url: "https://api.wanikani.com/v2/user",
            dataUpdatedAt: nil, data: user
        )
        guard let response = envelope as? T else {
            throw NSError(domain: "HeldSyncUserClient", code: 1)
        }
        return response
    }

    func waitUntilRequested() async {
        if requested { return }
        await withCheckedContinuation { requestObserver = $0 }
    }

    func release() {
        responseGate?.resume()
        responseGate = nil
    }
}

func syncTestSubject(
    id: Int = 2, meaning: String = "Ground", hiddenAt: Date? = nil, level: Int = 1
) -> SubjectData {
    SubjectData(
        id: id, object: "radical", url: "https://api.wanikani.com/v2/subjects/\(id)",
        dataUpdatedAt: nil,
        data: .radical(RadicalData(
            createdAt: Date(timeIntervalSince1970: 1_700_000_000), level: level,
            slug: "ground", hiddenAt: hiddenAt, documentURL: "https://www.wanikani.com/radicals/ground",
            characters: "一", characterImages: [],
            meanings: [Meaning(meaning: meaning, primary: true, acceptedAnswer: true)],
            auxiliaryMeanings: [], amalgamationSubjectIDs: [],
            meaningMnemonic: "Ground.", lessonPosition: 1, spacedRepetitionSystemID: 1
        ))
    )
}


@MainActor
private final class SyncTestAccount {
    var revision = 0
}

@MainActor
private final class SyncTestEnvironment {
    let faults = SyncStoreFaults()
    let account = SyncTestAccount()
    let persistence: PersistenceManager
    let preferences: PreferencesManager
    private let defaults: UserDefaults
    private let suite = "SyncManagerTests.\(UUID().uuidString)"

    init() throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        preferences = PreferencesManager(userDefaults: defaults)
        persistence = makeSyncPersistence(faults)
    }

    func clean() { defaults.removePersistentDomain(forName: suite) }

    func makeSync(client: NetworkClient, offlineReference: OfflineReferenceSyncContext? = nil) -> SyncManager {
        makeSync(
            api: WaniKaniAPI(networkClient: client, apiToken: "synthetic-token"), offlineReference: offlineReference)
    }

    func makeSync(api: WaniKaniAPI, offlineReference: OfflineReferenceSyncContext? = nil) -> SyncManager {
        let capturedRevision = account.revision
        return SyncManager(
            api: api, persistence: persistence, preferences: preferences,
            offlineReference: offlineReference,
            isCurrentAccount: { [weak account] in account?.revision == capturedRevision }
        )
    }
}

private struct FailingRevocationFiles: OfflineReferenceFiles {
    let base: ReferenceFaultFiles
    func read(_ name: String) throws -> Data? { try base.read(name) }
    func write(_ name: String, data: Data) throws {
        if name.hasSuffix(".revoked") { throw OfflineReferenceError.storageVerificationFailed }
        try base.write(name, data: data)
    }
    func remove(_ name: String) throws { try base.remove(name) }
    func payloadFilenames() throws -> [String] { try base.payloadFilenames() }
}

private func incrementalKanjiClient(
    _ user: User, full: CollectionEnvelope<SubjectData>, finalUser: User? = nil
) -> ControlledSyncClient {
    ControlledSyncClient(responses: [
        referenceUserEnvelope(user), referenceResetPage([]), subjectPage([]), assignmentPage([]),
        full, referenceUserEnvelope(finalUser ?? user), referenceResetPage([])
    ])
}

private func levelOneSyncSubjects() -> [SubjectData] {
    let date = Date(timeIntervalSince1970: 1_700_000_000)
    return (1...19).map { id in
        SubjectData(id: id, object: "kanji", url: "", dataUpdatedAt: nil, data: .kanji(KanjiData(
            createdAt: date, level: 1, slug: "local-\(id)", hiddenAt: id == 19 ? date : nil,
            documentURL: "", characters: "一",
            meanings: [Meaning(meaning: "One", primary: true, acceptedAnswer: true)], auxiliaryMeanings: [],
            readings: [Reading(reading: "いち", primary: true, acceptedAnswer: true)],
            componentSubjectIDs: [], amalgamationSubjectIDs: [], visuallySimilarSubjectIDs: [],
            meaningMnemonic: "", meaningHint: nil, readingMnemonic: "", readingHint: nil,
            lessonPosition: id, spacedRepetitionSystemID: 2
        )))
    }
}

private func referenceSyncUser(level: Int = 10) -> User {
    let value = User.mock(level: level)
    return User(id: value.id, username: value.username, level: value.level, profileURL: value.profileURL,
        startedAt: value.startedAt, subscription: Subscription(active: false, type: .free, maxLevelGranted: 3),
        preferences: value.preferences)
}

private func referenceUserEnvelope(_ user: User) -> ResourceEnvelope<User> {
    ResourceEnvelope(object: "user", url: "https://api.wanikani.com/v2/user", dataUpdatedAt: nil, data: user)
}

private func referenceResetPage(_ resets: [AccountReset], next: String? = nil) -> CollectionEnvelope<AccountReset> {
    CollectionEnvelope(object: "collection", url: "https://api.wanikani.com/v2/resets",
        pages: CollectionPage(perPage: 500, nextURL: next, previousURL: nil), totalCount: resets.count,
        dataUpdatedAt: nil, data: resets)
}

private func referenceSyncResponses(_ user: User) -> [Any] {
    [referenceUserEnvelope(user), referenceResetPage([]), subjectPage([syncTestSubject()], next: 2, total: 2),
     subjectPage([syncTestSubject(id: 3)], total: 2), assignmentPage([]),
     subjectPage([syncTestSubject()], next: 2, total: 2), subjectPage([syncTestSubject(id: 3)], total: 2),
     referenceUserEnvelope(user), referenceResetPage([])]
}

private actor ReferenceSyncClient: NetworkClient {
    let user: User
    private var subjectRequests = 0
    init(user: User) { self.user = user }
    func request<T: Decodable>(_ endpoint: Endpoint) async throws -> T {
        let value: Any
        switch endpoint.path {
        case "/user":
            value = ResourceEnvelope(
                object: "user", url: "https://api.wanikani.com/v2/user", dataUpdatedAt: nil, data: user)
        case "/resets":
            value = CollectionEnvelope<AccountReset>(object: "collection", url: "https://api.wanikani.com/v2/resets",
                pages: CollectionPage(perPage: 500, nextURL: nil, previousURL: nil), totalCount: 0, dataUpdatedAt: nil,
                data: [])
        case "/subjects":
            subjectRequests += 1
            value =
                subjectRequests % 2 == 1
                ? subjectPage([syncTestSubject()], next: 2, total: 2) : subjectPage([syncTestSubject(id: 3)], total: 2)
        case "/assignments": value = assignmentPage([])
        default: throw SyncTestFailure.transport
        }
        guard let result = value as? T else { throw SyncTestFailure.transport }
        return result
    }
}

private actor IncrementalReferenceClient: NetworkClient {
    private let user: User
    private var queries: [[String: String]] = []
    init(user: User) { self.user = user }
    func subjectQueries() -> [[String: String]] { queries }
    func request<T: Decodable>(_ endpoint: Endpoint) async throws -> T {
        let value: Any
        switch endpoint.path {
        case "/user": value = referenceUserEnvelope(user)
        case "/resets": value = referenceResetPage([])
        case "/assignments": value = assignmentPage([])
        case "/subjects":
            queries.append(endpoint.queryParameters)
            if endpoint.queryParameters["updated_after"] != nil {
                value = subjectPage([])
            } else if endpoint.queryParameters["page_after_id"] != nil {
                value = subjectPage([syncTestSubject(id: 3)], total: 2)
            } else {
                value = subjectPage([syncTestSubject(meaning: "Fresh reference")], next: 2, total: 2)
            }
        default: throw SyncTestFailure.transport
        }
        guard let result = value as? T else { throw SyncTestFailure.transport }
        return result
    }
}

// One held response and a queued response list are enough to test actual API
// pagination without timers, polling, live transport or a replacement store.
private actor ControlledSyncClient: NetworkClient {
    private let responses: [Any]
    private let holdAt: Int?
    private var requestedPaths: [String] = []
    private var queries: [[String: String]] = []
    private var gate: CheckedContinuation<Void, Never>?
    private var observer: CheckedContinuation<Void, Never>?
    private var held = false

    init(responses: [Any], holdAt: Int? = nil) {
        self.responses = responses
        self.holdAt = holdAt
    }

    func request<T: Decodable>(_ endpoint: Endpoint) async throws -> T {
        let index = requestedPaths.count
        requestedPaths.append(endpoint.path)
        if endpoint.path == "/subjects" { queries.append(endpoint.queryParameters) }
        if index == holdAt {
            held = true
            observer?.resume()
            observer = nil
            await withCheckedContinuation { gate = $0 }
        }
        guard index < responses.count else { throw SyncTestFailure.transport }
        if let error = responses[index] as? Error { throw error }
        guard let response = responses[index] as? T else {
            throw NSError(domain: "ControlledSyncClient.typeMismatch", code: index)
        }
        return response
    }

    func waitUntilHeld() async {
        if held { return }
        await withCheckedContinuation { observer = $0 }
    }

    func takeRelease() -> CheckedContinuation<Void, Never>? {
        defer { gate = nil }
        return gate
    }

    func release() { takeRelease()?.resume() }
    func paths() -> [String] { requestedPaths }
    func subjectQueries() -> [[String: String]] { queries }
}

private func syncUserEnvelope() -> ResourceEnvelope<User> {
    ResourceEnvelope(object: "user", url: "https://api.wanikani.com/v2/user", dataUpdatedAt: nil, data: .mock())
}

private func subjectPage(_ data: [SubjectData], next: Int? = nil, total: Int? = nil) -> CollectionEnvelope<SubjectData> {
    CollectionEnvelope(
        object: "collection", url: "https://api.wanikani.com/v2/subjects",
        pages: CollectionPage(perPage: 1, nextURL: next.map { "https://api.wanikani.com/v2/subjects?page_after_id=\($0)" }, previousURL: nil),
        totalCount: total ?? data.count, dataUpdatedAt: nil, data: data
    )
}

private func assignmentPage(_ data: [Assignment]) -> CollectionEnvelope<Assignment> {
    CollectionEnvelope(
        object: "collection", url: "https://api.wanikani.com/v2/assignments",
        pages: CollectionPage(perPage: 1000, nextURL: nil, previousURL: nil),
        totalCount: data.count, dataUpdatedAt: nil, data: data
    )
}

private func fullSyncResponses() -> [Any] {
    [
        syncUserEnvelope(), subjectPage([syncTestSubject()], next: 2, total: 2),
        subjectPage([syncTestSubject(id: 3)], total: 2), assignmentPage([
            syncTestAssignment(), syncTestAssignment(id: 3, subjectID: 3),
            syncTestAssignment(id: 4, srsStage: 1), syncTestAssignment(id: 5, unlockedAt: nil),
            syncTestAssignment(id: 6, startedAt: Date(timeIntervalSince1970: 1_700_000_000)),
            syncTestAssignment(id: 7, hidden: true)
        ])
    ]
}

private func syncProgressName(_ progress: SyncProgress) -> String {
    switch progress {
    case .starting: return "starting"
    case .syncingUser: return "user"
    case .syncingSubjects(let count): return "subjects:\(count)"
    case .syncingAssignments(let count): return "assignments:\(count)"
    case .completed: return "completed"
    case .failed: return "failed"
    }
}
