import Foundation

protocol StudySettingsSnapshotDataStoring: AnyObject {
    func load() throws -> Data?
    func replace(with data: Data) throws
    func mutate(_ transform: (Data?) throws -> Data?) throws
    func remove() throws
}

extension StudySettingsSnapshotDataStoring {
    func mutate(_ transform: (Data?) throws -> Data?) throws {
        if let updated = try transform(load()) {
            try replace(with: updated)
        } else {
            try remove()
        }
    }
}

public enum StudySettingsCompatibilityError: Error, Equatable, Sendable {
    case unsupportedVersion(Int)
}

private enum StudySettingsSnapshotStorageError: Error {
    case replacementFailed
    case rollbackFailed
    case storageLocationUnavailable
    case invalidPreference
}

protocol AtomicStudySettingsFileWriting: AnyObject {
    func writeAtomically(_ data: Data, to url: URL) throws
}

private final class FoundationAtomicStudySettingsFileWriter:
    AtomicStudySettingsFileWriting {
    func writeAtomically(_ data: Data, to url: URL) throws {
        try data.write(to: url, options: .atomic)
    }
}

final class AtomicFileStudySettingsSnapshotDataStore:
    StudySettingsSnapshotDataStoring {
    private static let transactionLock = NSLock()
    private let fileURL: URL
    private let fileManager: FileManager
    private let writer: any AtomicStudySettingsFileWriting

    init(
        fileURL: URL,
        fileManager: FileManager = .default,
        writer: any AtomicStudySettingsFileWriting = FoundationAtomicStudySettingsFileWriter()
    ) {
        self.fileURL = fileURL
        self.fileManager = fileManager
        self.writer = writer
    }

    func load() throws -> Data? {
        try Self.transactionLock.withLock {
            try loadUnlocked()
        }
    }

    private func loadUnlocked() throws -> Data? {
        guard fileManager.fileExists(atPath: fileURL.path) else { return nil }
        return try Data(contentsOf: fileURL)
    }

    func replace(with data: Data) throws {
        try Self.transactionLock.withLock {
            try replaceUnlocked(with: data)
        }
    }

    func mutate(_ transform: (Data?) throws -> Data?) throws {
        try Self.transactionLock.withLock {
            let current = try loadUnlocked()
            guard let updated = try transform(current) else {
                try removeUnlocked()
                return
            }
            try replaceUnlocked(with: updated, previousData: current)
        }
    }

    private func replaceUnlocked(with data: Data, previousData: Data? = nil) throws {
        let previousData = try previousData ?? loadUnlocked()
        do {
            try fileManager.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try writer.writeAtomically(data, to: fileURL)
            guard try loadUnlocked() == data else {
                throw StudySettingsSnapshotStorageError.replacementFailed
            }
        } catch {
            let currentMatchesPrevious: Bool
            do {
                currentMatchesPrevious = try loadUnlocked() == previousData
            } catch {
                currentMatchesPrevious = false
            }
            if currentMatchesPrevious {
                throw error
            }
            do {
                if let previousData {
                    try FoundationAtomicStudySettingsFileWriter()
                        .writeAtomically(previousData, to: fileURL)
                } else if fileManager.fileExists(atPath: fileURL.path) {
                    try fileManager.removeItem(at: fileURL)
                }
                guard try loadUnlocked() == previousData else {
                    throw StudySettingsSnapshotStorageError.rollbackFailed
                }
            } catch {
                throw StudySettingsSnapshotStorageError.rollbackFailed
            }
            throw error
        }
    }

    func remove() throws {
        try Self.transactionLock.withLock {
            try removeUnlocked()
        }
    }

    private func removeUnlocked() throws {
        guard fileManager.fileExists(atPath: fileURL.path) else { return }
        try fileManager.removeItem(at: fileURL)
    }

    static func productionStore(fileManager: FileManager = .default)
        -> any StudySettingsSnapshotDataStoring {
        guard let applicationSupport = fileManager.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first else {
            return UnavailableStudySettingsSnapshotDataStore()
        }
        return AtomicFileStudySettingsSnapshotDataStore(
            fileURL: applicationSupport
                .appendingPathComponent("WaniKani", isDirectory: true)
                .appendingPathComponent("study-settings-v1.json", isDirectory: false),
            fileManager: fileManager
        )
    }
}

private final class UnavailableStudySettingsSnapshotDataStore:
    StudySettingsSnapshotDataStoring {
    func load() throws -> Data? {
        throw StudySettingsSnapshotStorageError.storageLocationUnavailable
    }

    func replace(with _: Data) throws {
        throw StudySettingsSnapshotStorageError.storageLocationUnavailable
    }

    func remove() throws {
        throw StudySettingsSnapshotStorageError.storageLocationUnavailable
    }
}

private final class UserDefaultsStudySettingsSnapshotDataStore:
    StudySettingsSnapshotDataStoring {
    private static let key = "studySettingsSnapshot.v1"
    private let userDefaults: UserDefaults

    init(userDefaults: UserDefaults) {
        self.userDefaults = userDefaults
    }

    func load() throws -> Data? {
        userDefaults.data(forKey: Self.key)
    }

    func replace(with data: Data) throws {
        let previousData = try load()
        userDefaults.set(data, forKey: Self.key)
        guard try load() == data else {
            if let previousData {
                userDefaults.set(previousData, forKey: Self.key)
            } else {
                userDefaults.removeObject(forKey: Self.key)
            }
            throw StudySettingsSnapshotStorageError.replacementFailed
        }
    }

    func remove() throws {
        userDefaults.removeObject(forKey: Self.key)
    }
}

enum LessonSessionPersistenceField: Hashable, Sendable {
    case active
    case quarantine
    case marker
}

protocol LessonSessionPersistenceDataStoring: AnyObject {
    func data(for field: LessonSessionPersistenceField) -> Data?
    func isCorruptionMarked() -> Bool
    @discardableResult
    func replaceData(_ data: Data?, for field: LessonSessionPersistenceField) -> Bool
    @discardableResult
    func replaceCorruptionMarker(with isMarked: Bool) -> Bool
}

private final class UserDefaultsLessonSessionPersistenceDataStore:
    LessonSessionPersistenceDataStoring {
    private let userDefaults: UserDefaults

    init(userDefaults: UserDefaults) {
        self.userDefaults = userDefaults
    }

    func data(for field: LessonSessionPersistenceField) -> Data? {
        guard field != .marker else { return nil }
        return userDefaults.data(forKey: key(for: field))
    }

    func isCorruptionMarked() -> Bool {
        userDefaults.bool(forKey: key(for: .marker))
    }

    func replaceData(_ data: Data?, for field: LessonSessionPersistenceField) -> Bool {
        guard field != .marker else { return false }
        let key = key(for: field)
        if let data {
            userDefaults.set(data, forKey: key)
        } else {
            userDefaults.removeObject(forKey: key)
        }
        return userDefaults.data(forKey: key) == data
    }

    func replaceCorruptionMarker(with isMarked: Bool) -> Bool {
        let key = key(for: .marker)
        if isMarked {
            userDefaults.set(true, forKey: key)
        } else {
            userDefaults.removeObject(forKey: key)
        }
        return userDefaults.bool(forKey: key) == isMarked
            && (isMarked || userDefaults.object(forKey: key) == nil)
    }

    private func key(for field: LessonSessionPersistenceField) -> String {
        switch field {
        case .active: "lessonSession"
        case .quarantine: "lessonSession.quarantine.v1"
        case .marker: "lessonSession.corrupted.v1"
        }
    }
}

public final class PreferencesManager {
    private let userDefaults: UserDefaults
    private let reviewAutoAdvanceOwner: String?
    private let studySettingsDataStore: any StudySettingsSnapshotDataStoring
    private let lessonSessionDataStore: any LessonSessionPersistenceDataStoring

    public convenience init(reviewAutoAdvanceOwner: String? = nil) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.preferencesManager)
        self.init(
            userDefaults: .standard,
            reviewAutoAdvanceOwner: reviewAutoAdvanceOwner,
            studySettingsDataStore: AtomicFileStudySettingsSnapshotDataStore.productionStore(),
            lessonSessionDataStore: UserDefaultsLessonSessionPersistenceDataStore(
                userDefaults: .standard
            )
        )
    }

    public convenience init(userDefaults: UserDefaults, reviewAutoAdvanceOwner: String? = nil) {
        self.init(
            userDefaults: userDefaults,
            reviewAutoAdvanceOwner: reviewAutoAdvanceOwner,
            studySettingsDataStore: UserDefaultsStudySettingsSnapshotDataStore(
                userDefaults: userDefaults
            ),
            lessonSessionDataStore: UserDefaultsLessonSessionPersistenceDataStore(
                userDefaults: userDefaults
            )
        )
    }

    convenience init(
        userDefaults: UserDefaults,
        studySettingsDataStore: any StudySettingsSnapshotDataStoring
    ) {
        self.init(
            userDefaults: userDefaults,
            studySettingsDataStore: studySettingsDataStore,
            lessonSessionDataStore: UserDefaultsLessonSessionPersistenceDataStore(
                userDefaults: userDefaults
            )
        )
    }

    convenience init(
        userDefaults: UserDefaults,
        lessonSessionDataStore: any LessonSessionPersistenceDataStoring
    ) {
        self.init(
            userDefaults: userDefaults,
            studySettingsDataStore: UserDefaultsStudySettingsSnapshotDataStore(
                userDefaults: userDefaults
            ),
            lessonSessionDataStore: lessonSessionDataStore
        )
    }

    init(
        userDefaults: UserDefaults,
        reviewAutoAdvanceOwner: String? = nil,
        studySettingsDataStore: any StudySettingsSnapshotDataStoring,
        lessonSessionDataStore: any LessonSessionPersistenceDataStoring
    ) {
        self.userDefaults = userDefaults
        self.reviewAutoAdvanceOwner = reviewAutoAdvanceOwner
        self.studySettingsDataStore = studySettingsDataStore
        self.lessonSessionDataStore = lessonSessionDataStore
    }

    // MARK: - Keys

    private enum Keys {
        static let darkModeEnabled = "darkModeEnabled"
        static let themeModeRawValue = "themeModeRawValue"
        static let colorThemeRawValue = "colorThemeRawValue"
        static let notificationsEnabled = "notificationsEnabled"
        static let lessonsBatchSize = "lessonsBatchSize"
        static let autoplayAudio = "autoplayAudio"
        static let pronunciationVoicePreference = "pronunciationVoicePreference"
        static let lessonAudioAutoplay = "lessonAudioAutoplay"
        static let reviewAudioAutoplay = "reviewAudioAutoplay"
        static let extraStudyAudioAutoplay = "extraStudyAudioAutoplay"
        static let maximumDailyLessons = "maximumDailyLessons"
        static let interleaveAdvancedLessons = "interleaveAdvancedLessons"
        static let reviewSRSUpdateIndicator = "reviewSRSUpdateIndicator"
        static let reviewPresentationOrder = "reviewPresentationOrder"
        static let progressReviewComparisons = "progressReviewComparisons"
        static let lastSyncDate = "lastSyncDate"
        static let cachedAccountManifest = "cachedAccountManifest.v1"
        static let undoButtonEnabled = "undoButtonEnabled"
        static let reviewCorrectAnswerVisible = "reviewCorrectAnswerVisible"
        static let lessonSession = "lessonSession"
        static let lessonSessionQuarantine = "lessonSession.quarantine.v1"
        static let lessonSessionCorruptionMarker = "lessonSession.corrupted.v1"
    }

    // MARK: - Properties

    public var darkModeEnabled: Bool {
        get { userDefaults.bool(forKey: Keys.darkModeEnabled) }
        set { userDefaults.set(newValue, forKey: Keys.darkModeEnabled) }
    }

    /// Persisted app appearance mode raw value. `nil` identifies a pre-three-mode installation.
    public var themeModeRawValue: Int? {
        get { userDefaults.object(forKey: Keys.themeModeRawValue) as? Int }
        set {
            if let newValue {
                userDefaults.set(newValue, forKey: Keys.themeModeRawValue)
            } else {
                userDefaults.removeObject(forKey: Keys.themeModeRawValue)
            }
        }
    }

    /// Local app color preset. Unknown raw values are retained for forward compatibility.
    public var colorThemeRawValue: String? {
        get { userDefaults.object(forKey: Keys.colorThemeRawValue) as? String }
        set {
            if let newValue {
                userDefaults.set(newValue, forKey: Keys.colorThemeRawValue)
            } else {
                userDefaults.removeObject(forKey: Keys.colorThemeRawValue)
            }
        }
    }

    public var notificationsEnabled: Bool {
        get { userDefaults.bool(forKey: Keys.notificationsEnabled) }
        set { userDefaults.set(newValue, forKey: Keys.notificationsEnabled) }
    }

    public var lessonsBatchSize: Int {
        get {
            let value = userDefaults.integer(forKey: Keys.lessonsBatchSize)
            return value > 0 ? value : 5 // Default to 5
        }
        set { userDefaults.set(newValue, forKey: Keys.lessonsBatchSize) }
    }

    public var autoplayAudio: Bool {
        get { lessonAudioAutoplay }
        set { lessonAudioAutoplay = newValue }
    }

    public var pronunciationVoicePreference: PronunciationVoicePreference {
        get {
            guard let value = userDefaults.string(forKey: Keys.pronunciationVoicePreference) else {
                return .preferMasculine
            }
            return PronunciationVoicePreference(rawValue: value) ?? .preferMasculine
        }
        set { userDefaults.set(newValue.rawValue, forKey: Keys.pronunciationVoicePreference) }
    }

    public var lessonAudioAutoplay: Bool {
        get {
            if userDefaults.object(forKey: Keys.lessonAudioAutoplay) != nil {
                return userDefaults.bool(forKey: Keys.lessonAudioAutoplay)
            }
            return userDefaults.bool(forKey: Keys.autoplayAudio)
        }
        set {
            userDefaults.set(newValue, forKey: Keys.lessonAudioAutoplay)
            userDefaults.set(newValue, forKey: Keys.autoplayAudio)
        }
    }

    public var reviewAudioAutoplay: Bool {
        get { userDefaults.bool(forKey: Keys.reviewAudioAutoplay) }
        set { userDefaults.set(newValue, forKey: Keys.reviewAudioAutoplay) }
    }

    public var extraStudyAudioAutoplay: Bool {
        get { userDefaults.bool(forKey: Keys.extraStudyAudioAutoplay) }
        set { userDefaults.set(newValue, forKey: Keys.extraStudyAudioAutoplay) }
    }

    public var maximumDailyLessons: Int {
        get {
            guard userDefaults.object(forKey: Keys.maximumDailyLessons) != nil else { return 15 }
            return min(max(userDefaults.integer(forKey: Keys.maximumDailyLessons), 0), 100)
        }
        set { userDefaults.set(min(max(newValue, 0), 100), forKey: Keys.maximumDailyLessons) }
    }

    public var interleaveAdvancedLessons: Bool {
        get {
            guard userDefaults.object(forKey: Keys.interleaveAdvancedLessons) != nil else { return true }
            return userDefaults.bool(forKey: Keys.interleaveAdvancedLessons)
        }
        set { userDefaults.set(newValue, forKey: Keys.interleaveAdvancedLessons) }
    }

    public var reviewSRSUpdateIndicator: Bool {
        get {
            guard userDefaults.object(forKey: Keys.reviewSRSUpdateIndicator) != nil else { return true }
            return userDefaults.bool(forKey: Keys.reviewSRSUpdateIndicator)
        }
        set { userDefaults.set(newValue, forKey: Keys.reviewSRSUpdateIndicator) }
    }

    public var reviewPresentationOrder: ReviewPresentationOrder {
        get {
            guard let rawValue = userDefaults.string(forKey: Keys.reviewPresentationOrder) else {
                return .shuffled
            }
            return ReviewPresentationOrder(rawValue: rawValue) ?? .shuffled
        }
        set { userDefaults.set(newValue.rawValue, forKey: Keys.reviewPresentationOrder) }
    }

    public var progressReviewComparisons: [ProgressReviewComparison] {
        get {
            guard let data = userDefaults.data(forKey: Keys.progressReviewComparisons),
                  let decoded = try? JSONDecoder().decode([ProgressReviewComparison].self, from: data) else {
                return Self.defaultProgressReviewComparisons
            }
            let unique = decoded.reduce(into: [ProgressReviewComparison]()) { result, comparison in
                guard !result.contains(where: { $0.period == comparison.period }) else { return }
                result.append(comparison)
            }
            return unique.isEmpty ? Self.defaultProgressReviewComparisons : unique
        }
        set {
            let unique = newValue.reduce(into: [ProgressReviewComparison]()) { result, comparison in
                guard !result.contains(where: { $0.period == comparison.period }) else { return }
                result.append(comparison)
            }
            guard !unique.isEmpty, let data = try? JSONEncoder().encode(unique) else { return }
            userDefaults.set(data, forKey: Keys.progressReviewComparisons)
        }
    }

    public var lastSyncDate: Date? {
        get { userDefaults.object(forKey: Keys.lastSyncDate) as? Date }
        set { userDefaults.set(newValue, forKey: Keys.lastSyncDate) }
    }

    /// Opaque cache eligibility manifest written only after a successful full sync.
    public var cachedAccountManifestData: Data? {
        get { userDefaults.data(forKey: Keys.cachedAccountManifest) }
        set { userDefaults.set(newValue, forKey: Keys.cachedAccountManifest) }
    }

    public var reviewCorrectAnswerVisible: Bool {
        get { userDefaults.object(forKey: Keys.reviewCorrectAnswerVisible) as? Bool ?? true }
        set { userDefaults.set(newValue, forKey: Keys.reviewCorrectAnswerVisible) }
    }

    public var undoButtonEnabled: Bool {
        get {
            guard userDefaults.object(forKey: Keys.undoButtonEnabled) != nil else { return true }
            return userDefaults.bool(forKey: Keys.undoButtonEnabled)
        }
        set { userDefaults.set(newValue, forKey: Keys.undoButtonEnabled) }
    }

    private static let extraStudyPrefix = "WaniKani.Account.ExtraStudy.Session.v1."
    private static let studyJournals = [
        ("WaniKani.Account.Subject.StudyMaterialMutationKeys.v1", "WaniKani.Account.Subject.StudyMaterialMutation.v1."),
        ("WaniKani.Account.ExtraStudy.SessionKeys.v1", extraStudyPrefix)
    ]
    private static let accountJournals = studyJournals + [
        ("WaniKani.Account.Community.PendingMutationKeys.v1", "WaniKani.Account.Community.PendingMutations.v1."),
        ("WaniKani.Account.Community.ReplyDraftKeys.v1", "WaniKani.Account.Community.ReplyDrafts.v1.")
    ]

    var hasRetainedAccountMetadata: Bool {
        userDefaults.object(forKey: Keys.lastSyncDate) != nil
            || userDefaults.object(forKey: Keys.cachedAccountManifest) != nil
            // First login skips cleanup. Even completed history belongs to the old account.
            || userDefaults.dictionaryRepresentation().keys.contains { $0.hasPrefix(Self.extraStudyPrefix) }
    }

    /// Inspect the journal without loading a lesson (which can quarantine damaged data).
    var hasUnfinishedStudy: Bool {
        let values = userDefaults.dictionaryRepresentation()
        if values[Keys.lessonSession] != nil || values[Keys.lessonSessionQuarantine] != nil
            || values[Keys.lessonSessionCorruptionMarker] != nil { return true }
        // Registration can precede a first save or be interrupted. Inspect both
        // the registry and orphaned values rather than trusting either alone.
        for (registry, prefix) in Self.studyJournals {
            if let raw = values[registry] {
                guard let keys = raw as? [String] else { return true }
                if keys.contains(where: { !$0.hasPrefix(prefix) }) { return true }
            }
            for (key, value) in values where key.hasPrefix(prefix) {
                guard prefix == Self.extraStudyPrefix,
                      Self.isExtraStudyHistory(key: key, value: value) else { return true }
            }
        }
        return false
    }

    private static func isExtraStudyHistory(key: String, value: Any) -> Bool {
        // Only the primary SHA-256 key can hold history. Pending writes and
        // quarantine evidence still block even when they contain a valid rollover.
        let digest = String(key.dropFirst(extraStudyPrefix.count))
        guard OfflineReferenceIdentity.isDigest(digest),
              let data = value as? Data,
              let session = ExtraStudySessionSnapshot.decodeStoredSession(data),
              session.phase == .rollover,
              case .restored = session.validatedRestoration(legacyCatalog: nil) else { return false }
        return true
    }

    /// A torn registry write may leave an account-owned journal unindexed.
    /// Delete only known account keys, never arbitrary names from a damaged registry.
    func clearAccountJournals() throws {
        let keys = userDefaults.dictionaryRepresentation().keys.filter { key in
            Self.accountJournals.contains { key == $0.0 || key.hasPrefix($0.1) }
        }
        for key in keys { userDefaults.removeObject(forKey: key) }
        if keys.contains(where: { userDefaults.object(forKey: $0) != nil }) {
            throw LessonSessionPersistenceError.resetFailed
        }
    }

    public var lessonSession: LessonSessionSnapshot? {
        get {
            try? loadLessonSession()
        }
        set {
            if let newValue {
                try? saveLessonSession(newValue)
            } else {
                try? clearLessonSession()
            }
        }
    }

    /// Loads durable Lesson progress and quarantines undecodable bytes instead of silently
    /// starting a replacement session over damaged state.
    public func loadLessonSession() throws -> LessonSessionSnapshot? {
        if lessonSessionDataStore.isCorruptionMarked()
            || lessonSessionDataStore.data(for: .quarantine) != nil {
            _ = lessonSessionDataStore.replaceCorruptionMarker(with: true)
            throw LessonSessionPersistenceError.corruptedSessionQuarantined
        }
        guard let data = lessonSessionDataStore.data(for: .active) else { return nil }
        do {
            return try JSONDecoder().decode(LessonSessionSnapshot.self, from: data)
        } catch {
            // Establish and verify the blocking boundary before touching the only raw evidence.
            guard lessonSessionDataStore.replaceCorruptionMarker(with: true) else {
                throw LessonSessionPersistenceError.corruptedSessionQuarantined
            }
            guard lessonSessionDataStore.replaceData(data, for: .quarantine) else {
                throw LessonSessionPersistenceError.corruptedSessionQuarantined
            }
            guard lessonSessionDataStore.replaceData(nil, for: .active) else {
                throw LessonSessionPersistenceError.corruptedSessionQuarantined
            }
            throw LessonSessionPersistenceError.corruptedSessionQuarantined
        }
    }

    /// Replaces durable Lesson progress while preserving the last valid value on failure.
    public func saveLessonSession(_ session: LessonSessionSnapshot) throws {
        _ = try loadLessonSession()
        let data: Data
        do {
            data = try JSONEncoder().encode(session)
        } catch {
            throw LessonSessionPersistenceError.replacementFailed
        }
        let previousData = lessonSessionDataStore.data(for: .active)
        guard lessonSessionDataStore.replaceData(data, for: .active) else {
            _ = lessonSessionDataStore.replaceData(previousData, for: .active)
            throw LessonSessionPersistenceError.replacementFailed
        }
    }

    /// Removes ordinary Lesson progress but fails closed while corrupt data is quarantined.
    public func clearLessonSession() throws {
        _ = try loadLessonSession()
        guard lessonSessionDataStore.replaceData(nil, for: .active) else {
            throw LessonSessionPersistenceError.replacementFailed
        }
    }

    /// Explicitly removes active and quarantined Lesson progress.
    public func resetLessonSessionPersistence() throws {
        let previousActiveData = lessonSessionDataStore.data(for: .active)
        let previousQuarantineData = lessonSessionDataStore.data(for: .quarantine)
        guard lessonSessionDataStore.replaceCorruptionMarker(with: true) else {
            throw LessonSessionPersistenceError.resetFailed
        }
        guard lessonSessionDataStore.replaceData(nil, for: .active),
              lessonSessionDataStore.replaceData(nil, for: .quarantine),
              lessonSessionDataStore.replaceCorruptionMarker(with: false),
              lessonSessionDataStore.data(for: .active) == nil,
              lessonSessionDataStore.data(for: .quarantine) == nil,
              !lessonSessionDataStore.isCorruptionMarked() else {
            restoreBlockingLessonSessionState(
                activeData: previousActiveData,
                quarantineData: previousQuarantineData
            )
            throw LessonSessionPersistenceError.resetFailed
        }
    }

    /// Removes every account-owned Lesson persistence artifact during sign-out.
    public func clearLessonSessionAccountData() throws {
        let didClearActive = lessonSessionDataStore.replaceData(nil, for: .active)
        let didClearQuarantine = lessonSessionDataStore.replaceData(nil, for: .quarantine)
        let didClearMarker = lessonSessionDataStore.replaceCorruptionMarker(with: false)
        guard didClearActive, didClearQuarantine, didClearMarker else {
            throw LessonSessionPersistenceError.resetFailed
        }
    }

    private func restoreBlockingLessonSessionState(
        activeData: Data?,
        quarantineData: Data?
    ) {
        if !lessonSessionDataStore.replaceCorruptionMarker(with: true) {
            // Restoring raw evidence still makes a future load detect corruption and retry marker
            // staging even when this injected marker write itself failed.
            _ = lessonSessionDataStore.replaceData(
                activeData ?? quarantineData,
                for: .active
            )
        }
        if let activeData {
            _ = lessonSessionDataStore.replaceData(activeData, for: .active)
        }
        if let quarantineData {
            _ = lessonSessionDataStore.replaceData(quarantineData, for: .quarantine)
        }
    }

    // MARK: - Methods

    /// Loads the complete study-preference snapshot from one versioned value.
    ///
    /// Existing installations without that value retain their legacy per-key settings. Session
    /// sync time intentionally remains independent so sign-out can clear it without rewriting
    /// durable app preferences.
    public func loadStudySettingsSnapshot() throws -> StudySettingsSnapshot {
        guard let data = try studySettingsDataStore.load() else {
            return legacyStudySettingsSnapshot()
        }
        let persisted = try PersistedStudySettings.decode(data)
        return try persisted.snapshot(
            lastSyncDate: lastSyncDate,
            legacyReviewCorrectAnswerVisible: reviewCorrectAnswerVisible,
            currentOwner: reviewAutoAdvanceOwner
        )
    }

    /// Atomically replaces the complete study-preference snapshot as one versioned value.
    ///
    /// The legacy keys are mirrored only after the authoritative replacement succeeds, keeping
    /// older consumers compatible without allowing a partial legacy write to become authoritative.
    public func saveStudySettingsSnapshot(_ settings: StudySettingsSnapshot) throws {
        try settings.studyReminderConfiguration.validate()
        guard !settings.reviewAutoAdvance || reviewAutoAdvanceOwner?.isEmpty == false else {
            throw StudySettingsSnapshotStorageError.invalidPreference
        }
        let persisted = PersistedStudySettings(
            settings: settings, reviewAutoAdvanceOwner: settings.reviewAutoAdvance ? reviewAutoAdvanceOwner : nil
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(persisted)
        try studySettingsDataStore.mutate { current in
            if let current {
                let stored = try PersistedStudySettings.decode(current)
                _ = try stored.snapshot(lastSyncDate: self.lastSyncDate,
                    legacyReviewCorrectAnswerVisible: self.reviewCorrectAnswerVisible)
            }
            return data
        }
        applyLegacyStudySettings(settings)
    }

    /// Atomically updates the notification preference within the authoritative snapshot.
    public func updateStudyNotificationsEnabled(_ isEnabled: Bool) throws {
        let legacyFallback = legacyStudySettingsSnapshot()
        var saved: StudySettingsSnapshot?
        try studySettingsDataStore.mutate { data in
            let current: StudySettingsSnapshot
            var savedOwner: String?
            if let data {
                let persisted = try PersistedStudySettings.decode(data)
                savedOwner = persisted.reviewAutoAdvanceOwner
                current = try persisted.snapshot(
                    lastSyncDate: self.lastSyncDate,
                    legacyReviewCorrectAnswerVisible: self.reviewCorrectAnswerVisible
                )
            } else {
                current = legacyFallback
            }
            let updated = StudySettingsSnapshot(
                pronunciationVoicePreference: current.pronunciationVoicePreference,
                lessonAudioAutoplay: current.lessonAudioAutoplay,
                reviewAudioAutoplay: current.reviewAudioAutoplay,
                extraStudyAudioAutoplay: current.extraStudyAudioAutoplay,
                lessonBatchSize: current.lessonBatchSize,
                maximumDailyLessons: current.maximumDailyLessons,
                interleaveAdvancedLessons: current.interleaveAdvancedLessons,
                reviewSRSUpdateIndicator: current.reviewSRSUpdateIndicator,
                reviewPresentationOrder: current.reviewPresentationOrder,
                reviewPromptOrder: current.reviewPromptOrder,
                studyReminderConfiguration: current.studyReminderConfiguration,
                notificationsEnabled: isEnabled,
                undoButtonEnabled: current.undoButtonEnabled,
                reviewCorrectAnswerVisible: current.reviewCorrectAnswerVisible,
                reviewAutoAdvance: current.reviewAutoAdvance,
                lastSyncDate: current.lastSyncDate
            )
            saved = updated
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            return try encoder.encode(PersistedStudySettings(settings: updated, reviewAutoAdvanceOwner: savedOwner))
        }
        if let saved {
            applyLegacyStudySettings(saved)
        }
    }

    func legacyStudySettingsSnapshot() -> StudySettingsSnapshot {
        StudySettingsSnapshot(
            pronunciationVoicePreference: pronunciationVoicePreference,
            lessonAudioAutoplay: lessonAudioAutoplay,
            reviewAudioAutoplay: reviewAudioAutoplay,
            extraStudyAudioAutoplay: extraStudyAudioAutoplay,
            lessonBatchSize: min(max(lessonsBatchSize, 3), 10),
            maximumDailyLessons: maximumDailyLessons,
            interleaveAdvancedLessons: interleaveAdvancedLessons,
            reviewSRSUpdateIndicator: reviewSRSUpdateIndicator,
            reviewPresentationOrder: reviewPresentationOrder,
            notificationsEnabled: notificationsEnabled,
            undoButtonEnabled: undoButtonEnabled,
            reviewCorrectAnswerVisible: reviewCorrectAnswerVisible,
            lastSyncDate: lastSyncDate
        )
    }

    func safeDefaultStudySettingsSnapshot() -> StudySettingsSnapshot {
        StudySettingsSnapshot(
            pronunciationVoicePreference: .preferMasculine,
            lessonAudioAutoplay: false,
            reviewAudioAutoplay: false,
            extraStudyAudioAutoplay: false,
            lessonBatchSize: 5,
            maximumDailyLessons: 15,
            interleaveAdvancedLessons: true,
            reviewSRSUpdateIndicator: true,
            reviewPresentationOrder: .shuffled,
            notificationsEnabled: false,
            undoButtonEnabled: true,
            lastSyncDate: lastSyncDate
        )
    }

    private func applyLegacyStudySettings(_ settings: StudySettingsSnapshot) {
        pronunciationVoicePreference = settings.pronunciationVoicePreference
        lessonAudioAutoplay = settings.lessonAudioAutoplay
        reviewAudioAutoplay = settings.reviewAudioAutoplay
        extraStudyAudioAutoplay = settings.extraStudyAudioAutoplay
        lessonsBatchSize = min(max(settings.lessonBatchSize, 3), 10)
        maximumDailyLessons = settings.maximumDailyLessons
        interleaveAdvancedLessons = settings.interleaveAdvancedLessons
        reviewSRSUpdateIndicator = settings.reviewSRSUpdateIndicator
        reviewPresentationOrder = settings.reviewPresentationOrder
        notificationsEnabled = settings.notificationsEnabled
        undoButtonEnabled = settings.undoButtonEnabled
        reviewCorrectAnswerVisible = settings.reviewCorrectAnswerVisible
    }

    public func reset() {
        try? studySettingsDataStore.remove()
        let keys = [
            Keys.darkModeEnabled,
            Keys.themeModeRawValue,
            Keys.colorThemeRawValue,
            Keys.notificationsEnabled,
            Keys.lessonsBatchSize,
            Keys.autoplayAudio,
            Keys.pronunciationVoicePreference,
            Keys.lessonAudioAutoplay,
            Keys.reviewAudioAutoplay,
            Keys.extraStudyAudioAutoplay,
            Keys.maximumDailyLessons,
            Keys.interleaveAdvancedLessons,
            Keys.reviewSRSUpdateIndicator,
            Keys.reviewPresentationOrder,
            Keys.progressReviewComparisons,
            Keys.lastSyncDate,
            Keys.cachedAccountManifest,
            Keys.undoButtonEnabled,
            Keys.reviewCorrectAnswerVisible,
            Keys.lessonSession,
            Keys.lessonSessionQuarantine,
            Keys.lessonSessionCorruptionMarker
        ]
        keys.forEach { userDefaults.removeObject(forKey: $0) }
    }

    private static let defaultProgressReviewComparisons = [
        ProgressReviewComparison(period: .today, theme: .kanji),
        ProgressReviewComparison(period: .pastSevenDays, theme: .radical)
    ]
}

private struct PersistedStudySettings: Codable {
    let version: Int
    let studyReminderConfiguration: StudyReminderConfiguration?
    let pronunciationVoicePreference: String
    let lessonAudioAutoplay: Bool
    let reviewAudioAutoplay: Bool
    let extraStudyAudioAutoplay: Bool
    let lessonBatchSize: Int
    let maximumDailyLessons: Int
    let interleaveAdvancedLessons: Bool
    let reviewSRSUpdateIndicator: Bool
    let reviewPresentationOrder: String
    let reviewPromptOrder: ReviewPromptOrder?
    let notificationsEnabled: Bool
    let undoButtonEnabled: Bool
    // A stored false remains off; absent values use the current default.
    let reviewCorrectAnswerVisible: Bool?
    // A legacy device-wide Boolean cannot grant permission to submit reviews.
    let reviewAutoAdvanceOwner: String?

    private enum CodingKeys: String, CodingKey {
        case version
        case studyReminderConfiguration
        case pronunciationVoicePreference
        case lessonAudioAutoplay
        case reviewAudioAutoplay
        case extraStudyAudioAutoplay
        case lessonBatchSize
        case maximumDailyLessons
        case interleaveAdvancedLessons
        case reviewSRSUpdateIndicator
        case reviewPresentationOrder
        case reviewPromptOrder
        case notificationsEnabled
        case undoButtonEnabled
        case reviewCorrectAnswerVisible
        case reviewAutoAdvanceOwner
    }

    init(from decoder: Decoder) throws {
        let value = try decoder.container(keyedBy: CodingKeys.self)
        version = try value.decode(Int.self, forKey: .version)
        studyReminderConfiguration = version == 1 ? nil
            : try value.decode(StudyReminderConfiguration.self, forKey: .studyReminderConfiguration)
        pronunciationVoicePreference = try value.decode(String.self, forKey: .pronunciationVoicePreference)
        lessonAudioAutoplay = try value.decode(Bool.self, forKey: .lessonAudioAutoplay)
        reviewAudioAutoplay = try value.decode(Bool.self, forKey: .reviewAudioAutoplay)
        extraStudyAudioAutoplay = try value.decode(Bool.self, forKey: .extraStudyAudioAutoplay)
        lessonBatchSize = try value.decode(Int.self, forKey: .lessonBatchSize)
        maximumDailyLessons = try value.decode(Int.self, forKey: .maximumDailyLessons)
        interleaveAdvancedLessons = try value.decode(Bool.self, forKey: .interleaveAdvancedLessons)
        reviewSRSUpdateIndicator = try value.decode(Bool.self, forKey: .reviewSRSUpdateIndicator)
        reviewPresentationOrder = try value.decode(String.self, forKey: .reviewPresentationOrder)
        reviewPromptOrder = try value.decodeIfPresent(ReviewPromptOrder.self, forKey: .reviewPromptOrder)
        notificationsEnabled = try value.decode(Bool.self, forKey: .notificationsEnabled)
        undoButtonEnabled = try value.decode(Bool.self, forKey: .undoButtonEnabled)
        reviewCorrectAnswerVisible = try value.decodeIfPresent(Bool.self, forKey: .reviewCorrectAnswerVisible)
        reviewAutoAdvanceOwner = try value.decodeIfPresent(String.self, forKey: .reviewAutoAdvanceOwner)
    }

    init(settings: StudySettingsSnapshot, reviewAutoAdvanceOwner: String?) {
        version = 2
        studyReminderConfiguration = settings.studyReminderConfiguration
        pronunciationVoicePreference = settings.pronunciationVoicePreference.rawValue
        lessonAudioAutoplay = settings.lessonAudioAutoplay
        reviewAudioAutoplay = settings.reviewAudioAutoplay
        extraStudyAudioAutoplay = settings.extraStudyAudioAutoplay
        lessonBatchSize = min(max(settings.lessonBatchSize, 3), 10)
        maximumDailyLessons = min(max(settings.maximumDailyLessons, 0), 100)
        interleaveAdvancedLessons = settings.interleaveAdvancedLessons
        reviewSRSUpdateIndicator = settings.reviewSRSUpdateIndicator
        reviewPresentationOrder = settings.reviewPresentationOrder.rawValue
        reviewPromptOrder = settings.reviewPromptOrder
        notificationsEnabled = settings.notificationsEnabled
        undoButtonEnabled = settings.undoButtonEnabled
        reviewCorrectAnswerVisible = settings.reviewCorrectAnswerVisible
        self.reviewAutoAdvanceOwner = reviewAutoAdvanceOwner
    }

    static func decode(_ data: Data) throws -> PersistedStudySettings {
        struct Header: Decodable { let version: Int }
        let version = try JSONDecoder().decode(Header.self, from: data).version
        guard version == 1 || version == 2 else {
            throw StudySettingsCompatibilityError.unsupportedVersion(version)
        }
        return try JSONDecoder().decode(PersistedStudySettings.self, from: data)
    }

    func snapshot(
        lastSyncDate: Date?, legacyReviewCorrectAnswerVisible: Bool, currentOwner: String? = nil
    ) throws -> StudySettingsSnapshot {
        guard version == 1 || version == 2 else {
            throw StudySettingsCompatibilityError.unsupportedVersion(version)
        }
        let reminder: StudyReminderConfiguration
        if version == 1 { reminder = .defaults } else {
            guard let stored = studyReminderConfiguration else {
                throw StudySettingsSnapshotStorageError.invalidPreference
            }
            reminder = stored
        }
        try reminder.validate()
        guard let voice = PronunciationVoicePreference(
            rawValue: pronunciationVoicePreference
        ), let ordering = ReviewPresentationOrder(rawValue: reviewPresentationOrder) else {
            throw StudySettingsSnapshotStorageError.invalidPreference
        }
        return StudySettingsSnapshot(
            pronunciationVoicePreference: voice,
            lessonAudioAutoplay: lessonAudioAutoplay,
            reviewAudioAutoplay: reviewAudioAutoplay,
            extraStudyAudioAutoplay: extraStudyAudioAutoplay,
            lessonBatchSize: min(max(lessonBatchSize, 3), 10),
            maximumDailyLessons: min(max(maximumDailyLessons, 0), 100),
            interleaveAdvancedLessons: interleaveAdvancedLessons,
            reviewSRSUpdateIndicator: reviewSRSUpdateIndicator,
            reviewPresentationOrder: ordering,
            reviewPromptOrder: reviewPromptOrder ?? .spaced,
            studyReminderConfiguration: reminder,
            notificationsEnabled: notificationsEnabled,
            undoButtonEnabled: undoButtonEnabled,
            reviewCorrectAnswerVisible: reviewCorrectAnswerVisible ?? legacyReviewCorrectAnswerVisible,
            reviewAutoAdvance: currentOwner?.isEmpty == false && currentOwner == reviewAutoAdvanceOwner,
            lastSyncDate: lastSyncDate
        )
    }
}
