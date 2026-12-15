import Foundation
import SwiftData
import Testing
@testable import WaniKaniCore

/// Executes with real audited construction only in the existing OS-denied Core lane.
@MainActor
struct SessionManagerCompositionTests {
    @Test
    func emptyStudyMaterialLookupIsNotUnfinishedWork() throws {
        let name = "Imiyomi.tests.cache.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = PersistenceManager(inMemory: true)
        let session = SessionManager(
            persistenceManager: store, preferencesManager: PreferencesManager(userDefaults: defaults)
        )
        try store.replaceStudyMaterials([], forRequestedSubjectIDs: [42])
        #expect(try store.accountModelReadback().reviewSessionCount == 1)
        #expect(try !session.blocksLogin(replacingCredential: true))
        #expect(try session.blocksLogin(replacingCredential: false))
    }

    @Test(arguments: ["WaniKani.Account.Subject.StudyMaterialMutation.v1.orphan",
                      "WaniKani.Account.ExtraStudy.Session.v1.orphan.quarantine",
                      "WaniKani.Account.Community.ReplyDrafts.v1.orphan",
                      "WaniKani.Account.Community.PendingMutations.v1.orphan"])
    func deliberateSignOutAlsoRemovesOrphans(_ key: String) throws {
        let name = "Imiyomi.tests.recovery.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let session = SessionManager(persistenceManager: PersistenceManager(inMemory: true),
                                     preferencesManager: PreferencesManager(userDefaults: defaults))
        defaults.set(Data([1]), forKey: key)
        defaults.set("keep", forKey: "theme")
        try session.clearSession()
        #expect(defaults.object(forKey: key) == nil)
        #expect(defaults.string(forKey: "theme") == "keep")
        #expect(try !session.blocksLogin(replacingCredential: false))
    }

    @Test(arguments: ["lastSyncDate", "cachedAccountManifest.v1"])
    func credentialLossCannotTransferMetadata(_ key: String) throws {
        let name = "Imiyomi.tests.metadata.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(Data([1]), forKey: key)
        let session = SessionManager(persistenceManager: PersistenceManager(inMemory: true),
                                     preferencesManager: PreferencesManager(userDefaults: defaults))
        #expect(try session.blocksLogin(replacingCredential: false))
    }

    #if DEBUG
    // Mirrors finalReviewReturnsToTodayWithCompletionInsteadOfAcceptedFeedback.
    private func completedWrapUp() -> ReviewSessionSnapshot {
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        let subject = SubjectSnapshot(
            id: 101, object: "radical", characters: "日", slug: "sun-1", level: 1,
            meanings: [.init(meaning: "Sun", primary: true, acceptedAnswer: true)], readings: []
        )
        let attempt = ReviewAttemptSnapshot(
            id: UUID(), assignmentID: 1, subjectID: subject.id, characters: "日", subjectMeaning: "Sun",
            questionType: "Meaning", userAnswer: "Sun", wasCorrect: true, timestamp: now,
            startingSRSStage: 1, endingSRSStage: 2
        )
        return ReviewSessionSnapshot(
            state: "complete", phase: "answering", queuePolicy: "normal",
            currentItem: nil, currentPromptSource: nil, unseenQueue: [], activeQueue: [],
            readyOrder: [], delayedOrder: [], sessionItems: [], stepCount: 1, userAnswer: "",
            lastAnswerCorrect: nil, answerFeedbackHint: nil, submissionError: nil, retryAvailableAt: nil,
            pendingCommitAssignmentID: nil, attemptHistory: [attempt], undo: nil, canUndo: false,
            isRetryingUndoPersistence: false, isWrapUpEnabled: false, wrapUpRemainingCount: 0,
            timerModeEnabled: false, pendingHalfCompletionCount: 0, pronunciationRandomOffset: 17,
            queueRandomState: 42, localResourceBundle: .init(subjects: [subject]), savedAt: now
        )
    }

    @Test
    func acceptedFinalWrapUpAllowsTokenReplacement() throws {
        let name = "Imiyomi.tests.wrapUp.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = PersistenceManager(inMemory: true)
        let session = SessionManager(
            persistenceManager: store, preferencesManager: PreferencesManager(userDefaults: defaults)
        )
        let auth = AuthenticationManager.fixture(sessionManager: session)
        try #require(auth.login(apiKey: "fixture-first") == .authenticated(accountChanged: false))
        let saved = completedWrapUp()
        try store.saveReviewSession(saved)

        #expect(auth.loginDisposition(for: "fixture-rotation") == .confirmReplacement)
        #expect(try session.blocksLogin(replacingCredential: false))
        #expect(try store.fetchReviewSession() == saved)
        #expect(!store.context.hasChanges)
        #expect(auth.login(apiKey: "fixture-rotation") == .authenticated(accountChanged: true))
    }

    enum UnsafeReview: CaseIterable {
        case ready, feedback, unseen, queued, draft, pending, halfComplete, undo, retry, wrapUp
        case unstamped, duplicateAttempt, missingBundle, rebuilding, quarantined, corrupt, future, mismatched
        case unknownRow, archive, uncertainSubmission
    }

    private func invalidateCompletedSnapshot(
        _ json: inout [String: Any], saved: ReviewSessionSnapshot, evidence: UnsafeReview
    ) throws {
        switch evidence {
        case .unstamped, .duplicateAttempt:
            var attempts = try #require(json["attemptHistory"] as? [[String: Any]])
            if evidence == .unstamped {
                attempts[0]["endingSRSStage"] = nil
            } else {
                attempts.append(attempts[0])
            }
            json["attemptHistory"] = attempts
        case .missingBundle: json["localResourceBundle"] = nil
        case .rebuilding: json["needsQueueRebuildAfterQuarantine"] = true
        case .quarantined: json["quarantinedAttemptIDs"] = saved.attemptHistory.map { $0.id.uuidString }
        default:
            let item: [String: Any] = ["assignmentID": 1, "subjectID": 101, "subjectType": "radical",
                                       "questionType": "Meaning", "readyAtStep": 0, "srsStage": 2, "hidden": false]
            let key: [String: Any] = ["assignmentID": 1, "questionType": "Meaning"]
            let changes: [UnsafeReview: [String: Any]] = [
                .ready: ["state": "ready"],
                .feedback: ["phase": "feedback"],
                .unseen: ["unseenQueue": [item]],
                .queued: ["readyOrder": [key]],
                .draft: ["userAnswer": "Sun"],
                .pending: ["pendingCommitAssignmentID": 1],
                .halfComplete: ["pendingHalfCompletionCount": 1],
                .undo: ["canUndo": true],
                .retry: ["retryAvailableAt": try #require(json["savedAt"])],
                .wrapUp: ["isWrapUpEnabled": true]
            ]
            json.merge(try #require(changes[evidence])) { _, changed in changed }
        }
    }

    @Test(arguments: UnsafeReview.allCases)
    func unsafeReviewEvidenceStillBlocksReplacement(_ evidence: UnsafeReview) throws {
        let name = "Imiyomi.tests.reviewEvidence.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = PersistenceManager(inMemory: true)
        let session = SessionManager(
            persistenceManager: store, preferencesManager: PreferencesManager(userDefaults: defaults)
        )
        let saved = completedWrapUp()
        let encoded = try JSONEncoder().encode(saved)
        var json = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        var id = "active"
        var version = saved.version
        switch evidence {
        case .corrupt: json.removeAll()
        case .future:
            version += 1
            json["version"] = version
        case .mismatched: json["version"] = ReviewSessionSnapshot.legacyVersion
        case .unknownRow, .archive:
            try store.saveReviewSession(saved)
            id = evidence == .archive ? "quarantine.\(UUID().uuidString)" : "unknown"
        case .uncertainSubmission:
            let payload = ReviewMutationPayload(assignmentID: 1, subjectID: 101, subjectType: "radical",
                incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, createdAt: saved.savedAt)
            try store.saveReviewMutation(.init(
                payload: payload, phase: .reconciliationRequired, updatedAt: saved.savedAt
            ))
        default:
            try invalidateCompletedSnapshot(&json, saved: saved, evidence: evidence)
        }
        let data = try JSONSerialization.data(withJSONObject: json)
        if evidence != .corrupt {
            _ = try JSONDecoder().decode(ReviewSessionSnapshot.self, from: data)
        }
        let row = PersistentReviewSession(id: id, version: version, snapshotData: data, updatedAt: saved.savedAt)
        store.context.insert(row)
        try store.save()

        #expect(try session.blocksLogin(replacingCredential: true))
        #expect(row.snapshotData == data)
        #expect(!store.context.hasChanges)
    }

    @Test
    func missingCredentialCannotAdoptAStoredProfile() throws {
        let name = "Imiyomi.tests.orphan.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let persistence = PersistenceManager(inMemory: true)
        let preferences = PreferencesManager(userDefaults: defaults)
        let session = SessionManager(persistenceManager: persistence, preferencesManager: preferences)
        let auth = AuthenticationManager.fixture(sessionManager: session)
        persistence.saveUser(User.mock())
        preferences.colorThemeRawValue = "Classic"
        #expect(auth.loginDisposition(for: "fixture-new") == .unfinishedWork)
        #expect(auth.login(apiKey: "fixture-new") == .failed(.accountClear))
        #expect(auth.apiToken == nil)
        #expect(try persistence.accountModelReadback().userCount == 1)
        #expect(auth.logout() == .signedOut)
        #expect(try persistence.accountModelReadback().isEmpty)
        #expect(auth.login(apiKey: "fixture-new") == .authenticated(accountChanged: false))
        #expect(preferences.colorThemeRawValue == "Classic")
    }

    enum Unfinished: CaseIterable {
        case lesson, partialAnswer, unsent, unconfirmed, note, damagedLesson
    }

    @Test(arguments: Unfinished.allCases)
    func replacingATokenCannotDiscardLocalWork(_ work: Unfinished) throws {
        let name = "Imiyomi.tests.replacement.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let persistence = PersistenceManager(inMemory: true)
        let preferences = PreferencesManager(userDefaults: defaults)
        let session = SessionManager(persistenceManager: persistence, preferencesManager: preferences)
        let auth = AuthenticationManager.fixture(sessionManager: session)
        #expect(auth.login(apiKey: "fixture-first") == .authenticated(accountChanged: false))
        let instant = Date(timeIntervalSince1970: 1_700_000_000)
        let noteKey = "WaniKani.Account.Subject.StudyMaterialMutation.v1.fixture"
        switch work {
        case .lesson:
            try preferences.saveLessonSession(.init(remainingAssignmentIDs: [42], totalAssignmentCount: 2,
                phase: .quizzing, questionType: .reading, draftAnswer: "あ"))
        case .partialAnswer:
            try persistence.upsertPendingReview(.init(assignmentID: 42, subjectID: 420, subjectType: "kanji",
                hasReadings: true, meaningCompleted: true, readingCompleted: false,
                incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, updatedAt: instant))
        case .unsent, .unconfirmed:
            let payload = ReviewMutationPayload(assignmentID: 42, subjectID: 420, subjectType: "kanji",
                incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, createdAt: instant)
            try persistence.saveReviewMutation(.init(payload: payload,
                phase: work == .unsent ? .prepared : .reconciliationRequired, updatedAt: instant))
        case .note:
            defaults.set(Data("unfinished note".utf8), forKey: noteKey)
        case .damagedLesson:
            defaults.set(Data([0, 255]), forKey: "lessonSession.quarantine.v1")
        }
        let before = try persistence.accountModelReadback()
        let saved = defaults.persistentDomain(forName: name) as NSDictionary?
        #expect(auth.login(apiKey: "fixture-first") == .authenticated(accountChanged: false))
        let result = auth.login(apiKey: "fixture-rotation") {
            Issue.record("Do not even start account cleanup while saved work exists")
        }
        #expect(result == .failed(.accountClear))
        #expect(auth.apiToken == "fixture-first")
        #expect(try persistence.accountModelReadback() == before)
        #expect(defaults.persistentDomain(forName: name) as NSDictionary? == saved)
    }
    #endif
}

// MARK: - Sign-out and cleanup failures

extension SessionManagerCompositionTests {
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
