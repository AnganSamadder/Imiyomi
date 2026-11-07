import Foundation
import SwiftData
import Testing
@testable import WaniKaniCore

/// Executes with real audited construction only in the existing OS-denied Core lane.
@MainActor
struct SessionManagerCompositionTests {
    @Test
    func explicitStoreAndPreferencesAreClearedTogether() throws {
        let name = "com.wanikani.app.tests.session.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let persistence = PersistenceManager(inMemory: true)
        let preferences = PreferencesManager(userDefaults: defaults)
        let session = SessionManager(persistenceManager: persistence, preferencesManager: preferences)
        persistence.saveUser(User.mock())
        preferences.cachedAccountManifestData = Data([1, 2])
        preferences.lastSyncDate = Date(timeIntervalSince1970: 1)
        defaults.set(Data([3]), forKey: "lessonSession")
        defaults.set(Data([4]), forKey: "lessonSession.quarantine.v1")
        defaults.set(true, forKey: "lessonSession.corrupted.v1")
        #expect(try persistence.accountModelReadback().userCount == 1)

        try session.clearSession()

        #expect(try persistence.accountModelReadback().isEmpty)
        #expect(preferences.cachedAccountManifestData == nil)
        #expect(preferences.lastSyncDate == nil)
        for key in ["lessonSession", "lessonSession.quarantine.v1", "lessonSession.corrupted.v1"] {
            #expect(defaults.object(forKey: key) == nil)
        }
    }

    @Test
    func failedAccountClearDurablyRevokesPublishedAndHeldReference() async throws {
        let name = "com.wanikani.app.tests.session.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SessionReference-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = OfflineReferenceStore(directory: directory)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let scope = OfflineReferenceIdentity.digest("synthetic-token")
        let base = User.mock()
        let user = User(id: base.id, username: base.username, level: base.level, profileURL: base.profileURL,
            startedAt: base.startedAt, subscription: Subscription(active: false, type: .free, maxLevelGranted: 3),
            preferences: base.preferences)
        let attempt = try store.authority.begin(credentialScope: scope)
        try store.authority.observeAccess(OfflineReferenceAccess(user: user, observedAt: now), attempt: attempt)
        try store.authority.completeResetScan([], attempt: attempt)
        let receipt = try await store.publish(attempt: attempt, evidence: store.authority.evidence(for: attempt),
            subjects: [syncTestSubject()], sourceStartedAt: now, completedAt: now)
        let held = try await store.open(credentialScope: scope,
            userIdentityHash: OfflineReferenceIdentity.digest(user.id), at: now)
        let pending = Data([0, 255, 9])
        defaults.set(pending, forKey: "lessonSession.quarantine.v1")
        let persistence = PersistenceManager(inMemory: true,
            recentMistakeReviewFetcher: { try $0.fetch(FetchDescriptor<PersistentReview>()) },
            saveChanges: { _ in
                #expect(!store.authority.permitsLegacyPreview(credentialScope: scope, at: now))
                throw SessionTestFailure.save
            })
        let session = SessionManager(persistenceManager: persistence,
            preferencesManager: PreferencesManager(userDefaults: defaults), offlineReferenceAuthority: store.authority)

        #expect(throws: SessionTestFailure.save) { try session.clearSession() }

        let reconstructed = OfflineReferenceStore(directory: directory)
        #expect(!reconstructed.authority.permitsLegacyPreview(credentialScope: scope, at: now))
        do {
            _ = try await held.subject(id: 2, at: now)
            Issue.record("An already loaded reader survived account cleanup")
        } catch { /* Persisted revocation also blocks held readers. */ }
        #expect(defaults.data(forKey: "lessonSession.quarantine.v1") == pending)
        #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent(receipt.filename).path))
    }

    @Test
    func storeFailureRevokesManifestButPreservesPendingJournalAndWatermark() throws {
        let name = "com.wanikani.app.tests.session.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let fault = SessionSaveFault()
        let persistence = PersistenceManager(inMemory: true,
            recentMistakeReviewFetcher: { try $0.fetch(FetchDescriptor<PersistentReview>()) },
            saveChanges: { context in
                if fault.enabled {
                    #expect(defaults.object(forKey: "cachedAccountManifest.v1") == nil)
                    throw SessionTestFailure.save
                }
                try context.save()
            })
        let preferences = PreferencesManager(userDefaults: defaults)
        let session = SessionManager(persistenceManager: persistence, preferencesManager: preferences)
        persistence.saveUser(User.mock())
        try persistence.saveStudyMaterialSnapshot(StudyMaterialSnapshot(subjectID: 101,
            meaningNote: "committed synthetic note", readingNote: nil, meaningSynonyms: [],
            updatedAt: Date(timeIntervalSince1970: 1)))
        let seeded = try persistence.accountModelReadback()
        #expect(seeded.userCount == 1)
        #expect(seeded.studyMaterialCount == 1)
        #expect(!persistence.context.hasChanges)
        let watermark = Date(timeIntervalSince1970: 1)
        let pending = Data([0, 255, 9])
        preferences.cachedAccountManifestData = Data([1, 2])
        preferences.lastSyncDate = watermark
        defaults.set(pending, forKey: "lessonSession.quarantine.v1")

        fault.enabled = true
        #expect(throws: SessionTestFailure.save) { try session.clearSession() }
        // Original clear can have deleted rows before its save failure. This
        // asserts the metadata/journal order, not transaction rollback of rows.

        #expect(preferences.cachedAccountManifestData == nil)
        #expect(preferences.lastSyncDate == watermark)
        #expect(defaults.data(forKey: "lessonSession.quarantine.v1") == pending)
    }
}
private enum SessionTestFailure: Error { case save }

@MainActor
private final class SessionSaveFault { var enabled = false }
