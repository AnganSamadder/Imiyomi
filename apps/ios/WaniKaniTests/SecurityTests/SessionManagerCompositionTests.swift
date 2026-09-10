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
