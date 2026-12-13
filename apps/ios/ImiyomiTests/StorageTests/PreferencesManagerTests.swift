import XCTest
@testable import WaniKaniCore

final class PreferencesManagerTests: XCTestCase {

    var sut: PreferencesManager!
    var mockUserDefaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "PreferencesManagerTests.\(UUID().uuidString)"
        mockUserDefaults = UserDefaults(suiteName: suiteName)!
        sut = PreferencesManager(userDefaults: mockUserDefaults)
        mockUserDefaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        mockUserDefaults.removePersistentDomain(forName: suiteName)
        sut = nil
        mockUserDefaults = nil
        suiteName = nil
        super.tearDown()
    }

    private let extraStudyKey = "WaniKani.Account.ExtraStudy.Session.v1." + String(repeating: "a", count: 64)
    private let extraStudyRegistry = "WaniKani.Account.ExtraStudy.SessionKeys.v1"

    // Existing version-one history predates per-mode orders and pronunciation seeds.
    private func storedPractice(version: Int = 1, changes: [String: Any] = [:]) throws -> Data {
        let subject: [String: Any] = [
            "id": 42, "object": "vocabulary", "slug": "room", "level": 1,
            "meanings": [["text": "Room", "isPrimary": true, "isAcceptedAnswer": true]],
            "readings": [["text": "へや", "isPrimary": true, "isAcceptedAnswer": true]],
            "pronunciationAudios": []
        ]
        var snapshot: [String: Any] = [
            "phase": "rollover", "modeRawValue": "recentMistakes",
            "queueSubjectIDs": [42], "queueSubjects": [subject], "currentIndex": 1,
            "questionType": "meaning", "feedback": ["none": [:]], "userAnswer": "",
            "completedQuestionCount": 2, "completedSubjectCount": 1
        ]
        snapshot.merge(changes) { _, updated in updated }
        return try JSONSerialization.data(withJSONObject: ["version": version, "snapshot": snapshot])
    }

    func test_rolloverHistoryAllowsReplacementButRemainsAccountOwnedUntilCleanup() throws {
        let data = try storedPractice()
        mockUserDefaults.set(data, forKey: extraStudyKey)
        XCTAssertFalse(sut.hasUnfinishedStudy)
        XCTAssertTrue(sut.hasRetainedAccountMetadata)
        mockUserDefaults.set([extraStudyKey], forKey: extraStudyRegistry)
        XCTAssertFalse(sut.hasUnfinishedStudy)
        XCTAssertEqual(mockUserDefaults.data(forKey: extraStudyKey), data)
        try sut.clearAccountJournals()
        XCTAssertNil(mockUserDefaults.object(forKey: extraStudyKey))
        XCTAssertNil(mockUserDefaults.object(forKey: extraStudyRegistry))
        XCTAssertFalse(sut.hasRetainedAccountMetadata)
    }

    func test_invalidOrUnresolvedRolloverBlocksWithoutAlteringEvidence() throws {
        let changes: [[String: Any]] = [
            ["phase": "completed"], ["modeRawValue": "unknown"], ["queueSubjects": NSNull()],
            ["queueSubjectIDs": [43]], ["currentIndex": 0], ["completedSubjectCount": 0],
            ["completedQuestionCount": 1], ["questionType": "reading"], ["userAnswer": "draft"],
            ["feedback": ["correct": [:]]],
            ["pendingRolloverSubjectIDsByModeRawValue": ["recentMistakes": [43]]],
            ["pendingRolloverSubjectIDsByModeRawValue": ["recentMistakes": [42], "burnedItems": [1, 1]]]
        ]
        let invalid = try changes.map { try storedPractice(changes: $0) } + [storedPractice(version: 2), Data([0])]
        for (index, data) in invalid.enumerated() {
            mockUserDefaults.set(data, forKey: extraStudyKey)
            XCTAssertTrue(sut.hasUnfinishedStudy, "Invalid session \(index)")
            XCTAssertEqual(mockUserDefaults.data(forKey: extraStudyKey), data)
            XCTAssertNil(mockUserDefaults.object(forKey: extraStudyKey + ".quarantine"))
        }
    }

    func test_rolloverCannotMaskPendingQuarantinedOrOrphanedWork() throws {
        let history = try storedPractice(changes: [
            "pendingRolloverSubjectIDsByModeRawValue": ["recentMistakes": [42], "recentLessons": [8, 9]]
        ])
        mockUserDefaults.set(history, forKey: extraStudyKey)
        mockUserDefaults.set([extraStudyKey], forKey: extraStudyRegistry)
        XCTAssertFalse(sut.hasUnfinishedStudy)
        let otherKey = "WaniKani.Account.ExtraStudy.Session.v1." + String(repeating: "b", count: 64)
        let active = try storedPractice(changes: [
            "phase": "active", "currentIndex": 0, "completedSubjectCount": 0,
            "completedQuestionCount": 0, "userAnswer": "draft"
        ])
        let evidence: [(String, Any)] = [
            (extraStudyKey + ".pendingWrite", history), (extraStudyKey + ".quarantine", history),
            (extraStudyKey + ".corrupt", true), (otherKey, active), (otherKey, "unreadable"),
            ("WaniKani.Account.Subject.StudyMaterialMutation.v1.orphan", history),
            (extraStudyRegistry, [42]), (extraStudyRegistry, ["unrelated"])
        ]
        for (key, value) in evidence {
            mockUserDefaults.set(value, forKey: key)
            XCTAssertTrue(sut.hasUnfinishedStudy, key)
            mockUserDefaults.removeObject(forKey: key)
        }
    }

    func test_darkModeEnabled_defaultValue() {
        XCTAssertFalse(sut.darkModeEnabled)
    }

    func test_reviewCorrectAnswerVisible_defaultsOnAndPreservesExplicitOffAcrossSettingsUpdates() throws {
        XCTAssertTrue(sut.reviewCorrectAnswerVisible)
        XCTAssertTrue(try sut.loadStudySettingsSnapshot().reviewCorrectAnswerVisible)
        sut.reviewCorrectAnswerVisible = false
        try sut.saveStudySettingsSnapshot(sut.loadStudySettingsSnapshot())
        try sut.updateStudyNotificationsEnabled(true)
        let reloaded = PreferencesManager(userDefaults: mockUserDefaults)
        XCTAssertFalse(try reloaded.loadStudySettingsSnapshot().reviewCorrectAnswerVisible)
        try sut.saveStudySettingsSnapshot(StudySettingsSnapshot(
            autoplayAudio: false, lessonBatchSize: 5, undoButtonEnabled: true,
            reviewCorrectAnswerVisible: true, lastSyncDate: nil
        ))
        XCTAssertTrue(try reloaded.loadStudySettingsSnapshot().reviewCorrectAnswerVisible)
        sut.reviewCorrectAnswerVisible = false
        XCTAssertTrue(try reloaded.loadStudySettingsSnapshot().reviewCorrectAnswerVisible,
                      "An explicit atomic value remains authoritative over the legacy mirror.")
        reloaded.reset()
        XCTAssertTrue(try reloaded.loadStudySettingsSnapshot().reviewCorrectAnswerVisible)
    }

    func test_reviewCorrectAnswerVisible_missingFieldInExistingAtomicSettingsDefaultsOn() throws {
        try sut.saveStudySettingsSnapshot(sut.loadStudySettingsSnapshot())
        let data = try XCTUnwrap(mockUserDefaults.data(forKey: "studySettingsSnapshot.v1"))
        var payload = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        payload.removeValue(forKey: "reviewCorrectAnswerVisible")
        mockUserDefaults.set(try JSONSerialization.data(withJSONObject: payload), forKey: "studySettingsSnapshot.v1")
        XCTAssertTrue(try sut.loadStudySettingsSnapshot().reviewCorrectAnswerVisible)
        sut.reviewCorrectAnswerVisible = false
        XCTAssertFalse(try sut.loadStudySettingsSnapshot().reviewCorrectAnswerVisible)
        try sut.updateStudyNotificationsEnabled(true)
        XCTAssertFalse(try sut.loadStudySettingsSnapshot().reviewCorrectAnswerVisible)
    }

    func test_darkModeEnabled_getSet() {
        sut.darkModeEnabled = true

        XCTAssertTrue(sut.darkModeEnabled)
    }

    func test_themeModeRawValue_persistsAllThreeAppearanceModes() {
        XCTAssertNil(sut.themeModeRawValue)

        for rawValue in 0...2 {
            sut.themeModeRawValue = rawValue
            XCTAssertEqual(sut.themeModeRawValue, rawValue)
        }
    }

    func test_notificationsEnabled_defaultValue() {
        XCTAssertFalse(sut.notificationsEnabled)
    }

    func test_notificationsEnabled_getSet() {
        sut.notificationsEnabled = true

        XCTAssertTrue(sut.notificationsEnabled)
    }

    func test_lessonsBatchSize_defaultValue() {
        XCTAssertEqual(sut.lessonsBatchSize, 5)
    }

    func test_lessonsBatchSize_getSet() {
        sut.lessonsBatchSize = 10

        XCTAssertEqual(sut.lessonsBatchSize, 10)
    }

    func test_lessonsBatchSize_returnsDefaultWhenZero() {
        mockUserDefaults.set(0, forKey: "lessonsBatchSize")

        XCTAssertEqual(sut.lessonsBatchSize, 5)
    }

    func test_officialLessonAndReviewPreferences_defaultAndPersistIndependently() {
        XCTAssertEqual(sut.maximumDailyLessons, 15)
        XCTAssertTrue(sut.interleaveAdvancedLessons)
        XCTAssertTrue(sut.reviewSRSUpdateIndicator)
        XCTAssertEqual(sut.reviewPresentationOrder, .shuffled)

        sut.maximumDailyLessons = 42
        sut.interleaveAdvancedLessons = false
        sut.reviewSRSUpdateIndicator = false
        sut.reviewPresentationOrder = .lowerLevelsFirst

        XCTAssertEqual(sut.maximumDailyLessons, 42)
        XCTAssertFalse(sut.interleaveAdvancedLessons)
        XCTAssertFalse(sut.reviewSRSUpdateIndicator)
        XCTAssertEqual(sut.reviewPresentationOrder, .lowerLevelsFirst)
    }

    func test_progressReviewComparisons_defaultAndPersistConfiguredPeriodsAndThemes() {
        XCTAssertEqual(
            sut.progressReviewComparisons,
            [
                ProgressReviewComparison(period: .today, theme: .kanji),
                ProgressReviewComparison(period: .pastSevenDays, theme: .radical)
            ]
        )

        let configured = [
            ProgressReviewComparison(period: .thisMonth, theme: .vocabulary),
            ProgressReviewComparison(period: .allTime, theme: .kanji)
        ]
        sut.progressReviewComparisons = configured

        XCTAssertEqual(sut.progressReviewComparisons, configured)
    }

    func test_autoplayAudio_defaultValue() {
        XCTAssertFalse(sut.autoplayAudio)
    }

    func test_autoplayAudio_getSet() {
        sut.autoplayAudio = true

        XCTAssertTrue(sut.autoplayAudio)
    }

    func test_pronunciationVoicePreference_defaultsToPreferMasculineAndPersists() {
        XCTAssertEqual(sut.pronunciationVoicePreference, .preferMasculine)

        sut.pronunciationVoicePreference = .feminineOnly

        XCTAssertEqual(sut.pronunciationVoicePreference, .feminineOnly)
    }

    func test_lessonAudioAutoplay_migratesLegacyAutoplayPreference() {
        mockUserDefaults.set(true, forKey: "autoplayAudio")

        XCTAssertTrue(sut.lessonAudioAutoplay)

        sut.lessonAudioAutoplay = false

        XCTAssertFalse(sut.lessonAudioAutoplay)
    }

    func test_reviewAndExtraStudyAudioAutoplay_persistIndependently() {
        XCTAssertFalse(sut.reviewAudioAutoplay)
        XCTAssertFalse(sut.extraStudyAudioAutoplay)

        sut.reviewAudioAutoplay = true

        XCTAssertTrue(sut.reviewAudioAutoplay)
        XCTAssertFalse(sut.extraStudyAudioAutoplay)

        sut.extraStudyAudioAutoplay = true

        XCTAssertTrue(sut.reviewAudioAutoplay)
        XCTAssertTrue(sut.extraStudyAudioAutoplay)
    }

    func test_lastSyncDate_defaultValue() {
        XCTAssertNil(sut.lastSyncDate)
    }

    func test_lastSyncDate_getSet() {
        let now = Date()

        sut.lastSyncDate = now

        XCTAssertEqual(sut.lastSyncDate!.timeIntervalSince1970, now.timeIntervalSince1970, accuracy: 0.01)
    }

    func test_loadStudySettingsSnapshot_whenAtomicPayloadIsMissing_readsLegacyPreferences() throws {
        sut.pronunciationVoicePreference = .feminineOnly
        sut.lessonAudioAutoplay = true
        sut.reviewAudioAutoplay = true
        sut.extraStudyAudioAutoplay = false
        sut.lessonsBatchSize = 8
        sut.maximumDailyLessons = 24
        sut.interleaveAdvancedLessons = false
        sut.reviewSRSUpdateIndicator = false
        sut.reviewPresentationOrder = .lowerLevelsFirst
        sut.notificationsEnabled = true
        sut.undoButtonEnabled = false
        let syncDate = Date(timeIntervalSince1970: 1_767_225_600)
        sut.lastSyncDate = syncDate

        let snapshot = try sut.loadStudySettingsSnapshot()

        XCTAssertEqual(snapshot.pronunciationVoicePreference, .feminineOnly)
        XCTAssertTrue(snapshot.lessonAudioAutoplay)
        XCTAssertTrue(snapshot.reviewAudioAutoplay)
        XCTAssertFalse(snapshot.extraStudyAudioAutoplay)
        XCTAssertEqual(snapshot.lessonBatchSize, 8)
        XCTAssertEqual(snapshot.maximumDailyLessons, 24)
        XCTAssertFalse(snapshot.interleaveAdvancedLessons)
        XCTAssertFalse(snapshot.reviewSRSUpdateIndicator)
        XCTAssertEqual(snapshot.reviewPresentationOrder, .lowerLevelsFirst)
        XCTAssertTrue(snapshot.notificationsEnabled)
        XCTAssertFalse(snapshot.undoButtonEnabled)
        XCTAssertEqual(snapshot.lastSyncDate, syncDate)
    }

    private var legacyV1SettingsData: Data {
        Data("""
        {"version":1,"pronunciationVoicePreference":"preferMasculine","lessonAudioAutoplay":true,
        "reviewAudioAutoplay":true,"extraStudyAudioAutoplay":false,"lessonBatchSize":8,
        "maximumDailyLessons":24,"interleaveAdvancedLessons":false,"reviewSRSUpdateIndicator":false,
        "reviewPresentationOrder":"shuffled","notificationsEnabled":true,"undoButtonEnabled":false,
        "reviewCorrectAnswerVisible":false,"studyReminderConfiguration":"opaque-v1-extension"}
        """.utf8)
    }

    func test_v1ReadKeepsBytesAndDefaultsUntilSuccessfulV2Save() throws {
        let legacy = legacyV1SettingsData
        mockUserDefaults.set(legacy, forKey: "studySettingsSnapshot.v1")
        let loaded = try sut.loadStudySettingsSnapshot()
        XCTAssertEqual(loaded.studyReminderConfiguration, .defaults)
        XCTAssertEqual(loaded.lessonBatchSize, 8)
        XCTAssertEqual(loaded.maximumDailyLessons, 24)
        XCTAssertTrue(loaded.notificationsEnabled)
        XCTAssertFalse(loaded.reviewCorrectAnswerVisible)
        XCTAssertEqual(mockUserDefaults.data(forKey: "studySettingsSnapshot.v1"), legacy)
        try sut.saveStudySettingsSnapshot(loaded)
        let upgraded = try XCTUnwrap(mockUserDefaults.data(forKey: "studySettingsSnapshot.v1"))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: upgraded) as? [String: Any])
        XCTAssertEqual(object["version"] as? Int, 2)
        XCTAssertEqual(try sut.loadStudySettingsSnapshot(), loaded)
    }

    func test_configurationRoundTripsAndNotificationOnlyMutationPreservesIt() throws {
        let configuration = StudyReminderConfiguration(lessonMinuteOfDay: 480, reviewEnabled: false,
            quietHoursEnabled: true, quietStartMinuteOfDay: 1_200, quietEndMinuteOfDay: 360,
            minimumReviewCount: 12)
        try sut.saveStudySettingsSnapshot(makeStudySettings(lessonBatchSize: 8,
            reviewAudioAutoplay: true, configuration: configuration))
        let reloaded = PreferencesManager(userDefaults: mockUserDefaults)
        XCTAssertEqual(try reloaded.loadStudySettingsSnapshot().studyReminderConfiguration, configuration)
        try reloaded.updateStudyNotificationsEnabled(true)
        XCTAssertEqual(try reloaded.loadStudySettingsSnapshot().studyReminderConfiguration, configuration)
        XCTAssertTrue(try reloaded.loadStudySettingsSnapshot().notificationsEnabled)
    }

    func test_v2MissingOrInvalidConfigurationBlocksReadAndWriteWithoutReplacingBytes() throws {
        try sut.saveStudySettingsSnapshot(makeStudySettings(lessonBatchSize: 5, reviewAudioAutoplay: false))
        let data = try XCTUnwrap(mockUserDefaults.data(forKey: "studySettingsSnapshot.v1"))
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "studyReminderConfiguration")
        let missing = try JSONSerialization.data(withJSONObject: object)
        object["studyReminderConfiguration"] = ["lessonMinuteOfDay": 1_440, "reviewEnabled": true,
            "quietHoursEnabled": false, "quietStartMinuteOfDay": 1_320, "quietEndMinuteOfDay": 420]
        for bytes in [missing, try JSONSerialization.data(withJSONObject: object)] {
            mockUserDefaults.set(bytes, forKey: "studySettingsSnapshot.v1")
            XCTAssertThrowsError(try sut.loadStudySettingsSnapshot())
            XCTAssertThrowsError(try sut.saveStudySettingsSnapshot(
                makeStudySettings(lessonBatchSize: 9, reviewAudioAutoplay: true)))
            XCTAssertEqual(mockUserDefaults.data(forKey: "studySettingsSnapshot.v1"), bytes)
        }
    }

    func test_futureHeaderIsReportedBeforeUnknownRequiredFieldsAreDecoded() throws {
        let bytes = Data("{\"version\":99,\"unknown\":true}".utf8)
        mockUserDefaults.set(bytes, forKey: "studySettingsSnapshot.v1")
        XCTAssertThrowsError(try sut.loadStudySettingsSnapshot()) { error in
            XCTAssertEqual(error as? StudySettingsCompatibilityError, .unsupportedVersion(99))
        }
        XCTAssertThrowsError(try sut.updateStudyNotificationsEnabled(true))
        XCTAssertEqual(mockUserDefaults.data(forKey: "studySettingsSnapshot.v1"), bytes)
    }

    func test_failedUpgradeRetainsExactV1Payload() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PreferencesManagerTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("study-settings.json")
        let legacy = legacyV1SettingsData
        try legacy.write(to: url, options: .atomic)
        let writer = CorruptingAtomicStudySettingsFileWriter()
        writer.corruptNextWrite = true
        sut = PreferencesManager(userDefaults: mockUserDefaults,
            studySettingsDataStore: AtomicFileStudySettingsSnapshotDataStore(fileURL: url, writer: writer))
        XCTAssertThrowsError(try sut.saveStudySettingsSnapshot(sut.loadStudySettingsSnapshot()))
        XCTAssertEqual(try Data(contentsOf: url), legacy)
        XCTAssertEqual(try sut.loadStudySettingsSnapshot().studyReminderConfiguration, .defaults)
    }

    func test_fullSave_refusesUnreadableAuthoritativeSettingsWithoutChangingBytesOrMirrors() throws {
        let durable = makeStudySettings(lessonBatchSize: 5, reviewAudioAutoplay: false)
        try sut.saveStudySettingsSnapshot(durable)
        let valid = try XCTUnwrap(mockUserDefaults.data(forKey: "studySettingsSnapshot.v1"))
        var future = try XCTUnwrap(JSONSerialization.jsonObject(with: valid) as? [String: Any])
        future["version"] = 99
        future["futureReminderPolicy"] = ["keep": "unchanged"]
        var invalid = try XCTUnwrap(JSONSerialization.jsonObject(with: valid) as? [String: Any])
        invalid["reviewPresentationOrder"] = "future-order"
        let unreadable = [try JSONSerialization.data(withJSONObject: future),
            Data("{invalid".utf8), try JSONSerialization.data(withJSONObject: invalid)]
        for bytes in unreadable {
            mockUserDefaults.set(bytes, forKey: "studySettingsSnapshot.v1")
            XCTAssertThrowsError(try sut.loadStudySettingsSnapshot())
            XCTAssertThrowsError(try sut.saveStudySettingsSnapshot(
                makeStudySettings(lessonBatchSize: 9, reviewAudioAutoplay: true)))
            XCTAssertEqual(mockUserDefaults.data(forKey: "studySettingsSnapshot.v1"), bytes)
            XCTAssertEqual(sut.lessonsBatchSize, durable.lessonBatchSize)
            XCTAssertEqual(sut.reviewAudioAutoplay, durable.reviewAudioAutoplay)
        }
    }

    func test_saveStudySettingsSnapshot_whenAtomicReplacementFails_preservesDurableSnapshot() throws {
        let dataStore = FaultInjectingStudySettingsSnapshotDataStore()
        sut = PreferencesManager(
            userDefaults: mockUserDefaults,
            studySettingsDataStore: dataStore
        )
        let durable = makeStudySettings(lessonBatchSize: 5, reviewAudioAutoplay: false)
        try sut.saveStudySettingsSnapshot(durable)
        let durableData = dataStore.data
        dataStore.shouldFailReplacement = true

        XCTAssertThrowsError(
            try sut.saveStudySettingsSnapshot(
                makeStudySettings(lessonBatchSize: 9, reviewAudioAutoplay: true)
            )
        )

        XCTAssertEqual(dataStore.data, durableData)
        XCTAssertEqual(try sut.loadStudySettingsSnapshot(), durable)
    }

    func test_loadStudySettingsSnapshot_afterAtomicSave_usesSnapshotButKeepsSessionSyncDateIndependent() throws {
        let dataStore = FaultInjectingStudySettingsSnapshotDataStore()
        sut = PreferencesManager(
            userDefaults: mockUserDefaults,
            studySettingsDataStore: dataStore
        )
        let saved = makeStudySettings(
            lessonBatchSize: 7,
            reviewAudioAutoplay: true,
            lastSyncDate: Date(timeIntervalSince1970: 100)
        )
        try sut.saveStudySettingsSnapshot(saved)
        let currentSyncDate = Date(timeIntervalSince1970: 200)
        sut.lastSyncDate = currentSyncDate

        let loaded = try sut.loadStudySettingsSnapshot()

        XCTAssertEqual(loaded.lessonBatchSize, 7)
        XCTAssertTrue(loaded.reviewAudioAutoplay)
        XCTAssertEqual(loaded.lastSyncDate, currentSyncDate)
    }

    func test_atomicFileStore_roundTripsTheAuthoritativeSnapshot() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PreferencesManagerTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = AtomicFileStudySettingsSnapshotDataStore(
            fileURL: directory.appendingPathComponent("study-settings.json")
        )
        sut = PreferencesManager(
            userDefaults: mockUserDefaults,
            studySettingsDataStore: store
        )
        let expected = makeStudySettings(lessonBatchSize: 8, reviewAudioAutoplay: true)

        try sut.saveStudySettingsSnapshot(expected)

        XCTAssertEqual(try sut.loadStudySettingsSnapshot(), expected)
    }

    func test_atomicFileStore_fullSavePreservesAFormatPromotedByAnotherWriter() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PreferencesManagerTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let fileURL = directory.appendingPathComponent("study-settings.json")
        let store = AtomicFileStudySettingsSnapshotDataStore(fileURL: fileURL)
        sut = PreferencesManager(userDefaults: mockUserDefaults, studySettingsDataStore: store)
        try sut.saveStudySettingsSnapshot(makeStudySettings(lessonBatchSize: 5, reviewAudioAutoplay: false))
        var future = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: fileURL)) as? [String: Any])
        future["version"] = 99
        future["futureReminderPolicy"] = ["keep": "unchanged"]
        let promoted = try JSONSerialization.data(withJSONObject: future)
        try promoted.write(to: fileURL, options: .atomic)
        XCTAssertThrowsError(try sut.saveStudySettingsSnapshot(
            makeStudySettings(lessonBatchSize: 9, reviewAudioAutoplay: true)))
        XCTAssertEqual(try Data(contentsOf: fileURL), promoted)
        XCTAssertEqual(sut.lessonsBatchSize, 5)
        XCTAssertFalse(sut.reviewAudioAutoplay)
        XCTAssertThrowsError(try sut.updateStudyNotificationsEnabled(true))
        XCTAssertEqual(try Data(contentsOf: fileURL), promoted)
    }

    func test_atomicFileStore_whenVerificationFails_restoresThePreviousSnapshot() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PreferencesManagerTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let writer = CorruptingAtomicStudySettingsFileWriter()
        let store = AtomicFileStudySettingsSnapshotDataStore(
            fileURL: directory.appendingPathComponent("study-settings.json"),
            writer: writer
        )
        sut = PreferencesManager(
            userDefaults: mockUserDefaults,
            studySettingsDataStore: store
        )
        let durable = makeStudySettings(lessonBatchSize: 5, reviewAudioAutoplay: false)
        try sut.saveStudySettingsSnapshot(durable)
        writer.corruptNextWrite = true

        XCTAssertThrowsError(
            try sut.saveStudySettingsSnapshot(
                makeStudySettings(lessonBatchSize: 9, reviewAudioAutoplay: true)
            )
        )

        XCTAssertEqual(try sut.loadStudySettingsSnapshot(), durable)
    }

    func test_atomicFileStores_forTheSameURL_neverOverlapReplacementTransactions() {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PreferencesManagerTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let fileURL = directory.appendingPathComponent("study-settings.json")
        let writer = OverlapDetectingAtomicStudySettingsFileWriter()
        let first = AtomicFileStudySettingsSnapshotDataStore(fileURL: fileURL, writer: writer)
        let second = AtomicFileStudySettingsSnapshotDataStore(fileURL: fileURL, writer: writer)
        let group = DispatchGroup()

        for (store, value) in [(first, "first"), (second, "second")] {
            group.enter()
            DispatchQueue.global().async {
                defer { group.leave() }
                try? store.replace(with: Data(value.utf8))
            }
        }

        XCTAssertEqual(group.wait(timeout: .now() + 3), .success)
        XCTAssertEqual(writer.maximumConcurrentWrites, 1)
    }

    func test_updateStudyNotificationsEnabled_usesOneAtomicDataStoreMutation() throws {
        let dataStore = MutationRecordingStudySettingsSnapshotDataStore()
        sut = PreferencesManager(
            userDefaults: mockUserDefaults,
            studySettingsDataStore: dataStore
        )
        try sut.saveStudySettingsSnapshot(
            makeStudySettings(lessonBatchSize: 8, reviewAudioAutoplay: true)
        )
        XCTAssertEqual(dataStore.mutateCallCount, 1, "Full saves must validate and replace in one mutation")
        dataStore.mutateCallCount = 0
        dataStore.replaceCallCount = 0

        try sut.updateStudyNotificationsEnabled(true)

        XCTAssertEqual(dataStore.mutateCallCount, 1)
        XCTAssertEqual(dataStore.replaceCallCount, 0)
        let loaded = try sut.loadStudySettingsSnapshot()
        XCTAssertTrue(loaded.notificationsEnabled)
        XCTAssertEqual(loaded.lessonBatchSize, 8)
        XCTAssertTrue(loaded.reviewAudioAutoplay)
    }

    func test_reset_clearsAllPreferences() {
        sut.darkModeEnabled = true
        sut.themeModeRawValue = 1
        sut.notificationsEnabled = true
        sut.lessonsBatchSize = 10
        sut.pronunciationVoicePreference = .feminineOnly
        sut.lessonAudioAutoplay = true
        sut.reviewAudioAutoplay = true
        sut.extraStudyAudioAutoplay = true
        sut.maximumDailyLessons = 42
        sut.interleaveAdvancedLessons = false
        sut.reviewSRSUpdateIndicator = false
        sut.reviewPresentationOrder = .lowerSRSStagesFirst
        sut.progressReviewComparisons = [
            ProgressReviewComparison(period: .allTime, theme: .vocabulary)
        ]
        sut.lastSyncDate = Date()

        sut.reset()

        XCTAssertFalse(sut.darkModeEnabled)
        XCTAssertNil(sut.themeModeRawValue)
        XCTAssertFalse(sut.notificationsEnabled)
        XCTAssertEqual(sut.lessonsBatchSize, 5)
        XCTAssertEqual(sut.pronunciationVoicePreference, .preferMasculine)
        XCTAssertFalse(sut.lessonAudioAutoplay)
        XCTAssertFalse(sut.reviewAudioAutoplay)
        XCTAssertFalse(sut.extraStudyAudioAutoplay)
        XCTAssertEqual(sut.maximumDailyLessons, 15)
        XCTAssertTrue(sut.interleaveAdvancedLessons)
        XCTAssertTrue(sut.reviewSRSUpdateIndicator)
        XCTAssertEqual(sut.reviewPresentationOrder, .shuffled)
        XCTAssertEqual(
            sut.progressReviewComparisons,
            [
                ProgressReviewComparison(period: .today, theme: .kanji),
                ProgressReviewComparison(period: .pastSevenDays, theme: .radical)
            ]
        )
        XCTAssertNil(sut.lastSyncDate)
    }

    private func makeStudySettings(
        lessonBatchSize: Int,
        reviewAudioAutoplay: Bool,
        configuration: StudyReminderConfiguration = .defaults,
        lastSyncDate: Date? = nil
    ) -> StudySettingsSnapshot {
        StudySettingsSnapshot(
            pronunciationVoicePreference: .preferMasculine,
            lessonAudioAutoplay: true,
            reviewAudioAutoplay: reviewAudioAutoplay,
            extraStudyAudioAutoplay: false,
            lessonBatchSize: lessonBatchSize,
            maximumDailyLessons: 15,
            interleaveAdvancedLessons: true,
            reviewSRSUpdateIndicator: true,
            reviewPresentationOrder: .shuffled,
            studyReminderConfiguration: configuration,
            notificationsEnabled: false,
            undoButtonEnabled: true,
            lastSyncDate: lastSyncDate
        )
    }
}

private final class FaultInjectingStudySettingsSnapshotDataStore:
    StudySettingsSnapshotDataStoring {
    var data: Data?
    var shouldFailReplacement = false

    func load() throws -> Data? {
        data
    }

    func replace(with data: Data) throws {
        if shouldFailReplacement {
            throw TestStudySettingsStoreError.replacementFailed
        }
        self.data = data
    }

    func remove() throws {
        data = nil
    }
}

private final class CorruptingAtomicStudySettingsFileWriter: AtomicStudySettingsFileWriting {
    var corruptNextWrite = false

    func writeAtomically(_ data: Data, to url: URL) throws {
        let output = corruptNextWrite ? Data("corrupt".utf8) : data
        corruptNextWrite = false
        try output.write(to: url, options: .atomic)
    }
}

private final class OverlapDetectingAtomicStudySettingsFileWriter:
    AtomicStudySettingsFileWriting, @unchecked Sendable {
    private let lock = NSLock()
    private var activeWrites = 0
    private var observedMaximum = 0

    var maximumConcurrentWrites: Int {
        lock.withLock { observedMaximum }
    }

    func writeAtomically(_ data: Data, to url: URL) throws {
        lock.withLock {
            activeWrites += 1
            observedMaximum = max(observedMaximum, activeWrites)
        }
        Thread.sleep(forTimeInterval: 0.1)
        defer { lock.withLock { activeWrites -= 1 } }
        try data.write(to: url, options: .atomic)
    }
}

private final class MutationRecordingStudySettingsSnapshotDataStore:
    StudySettingsSnapshotDataStoring {
    var data: Data?
    var replaceCallCount = 0
    var mutateCallCount = 0

    func load() throws -> Data? { data }

    func replace(with data: Data) throws {
        replaceCallCount += 1
        self.data = data
    }

    func mutate(_ transform: (Data?) throws -> Data?) throws {
        mutateCallCount += 1
        data = try transform(data)
    }

    func remove() throws { data = nil }
}

private enum TestStudySettingsStoreError: Error {
    case replacementFailed
}
