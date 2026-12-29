import Foundation
import Testing
import WaniKaniCore

struct ReviewPromptOrderPersistenceTests {
    @Test
    func isolatedStoresKeepPriorityAndOrderAcrossUnrelatedWritesAndLegacyLoads() throws {
        let name = "ReviewPromptOrderTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        let other = try #require(UserDefaults(suiteName: name + ".other"))
        defer {
            defaults.removePersistentDomain(forName: name)
            other.removePersistentDomain(forName: name + ".other")
        }
        let store = PreferencesManager(userDefaults: defaults)
        #expect(try store.loadStudySettingsSnapshot().reviewPromptOrder == .spaced)
        try store.saveStudySettingsSnapshot(StudySettingsSnapshot(
            autoplayAudio: true, lessonBatchSize: 7, reviewPresentationOrder: .apprenticeFirst,
            reviewPromptOrder: .readingFirst, undoButtonEnabled: false, lastSyncDate: nil
        ))
        try store.updateStudyNotificationsEnabled(true)
        let saved = try PreferencesManager(userDefaults: defaults).loadStudySettingsSnapshot()
        #expect(saved.reviewPromptOrder == .readingFirst)
        #expect(saved.reviewPresentationOrder == .apprenticeFirst)
        #expect(saved.notificationsEnabled)
        #expect(try PreferencesManager(userDefaults: other).loadStudySettingsSnapshot().reviewPromptOrder == .spaced)

        let key = "studySettingsSnapshot.v1"
        let data = try #require(defaults.data(forKey: key))
        var legacy = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        legacy.removeValue(forKey: "reviewPromptOrder")
        defaults.set(try JSONSerialization.data(withJSONObject: legacy), forKey: key)
        let recovered = try store.loadStudySettingsSnapshot()
        #expect(recovered.reviewPromptOrder == .spaced)
        #expect(recovered.reviewPresentationOrder == .apprenticeFirst)
        #expect(recovered.lessonBatchSize == 7)
        #expect(recovered.undoButtonEnabled == false)
    }
}
