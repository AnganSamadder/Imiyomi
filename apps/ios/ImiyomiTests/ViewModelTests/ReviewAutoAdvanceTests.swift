import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct ReviewAutoAdvanceTests {
    private let repository = MockReviewSessionRepository()
    private let subjects = MockSubjectDetailRepository()
    private let relations = MockSubjectRelationsRepository()
    private let materials = MockStudyMaterialRepository()
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    private func preferences(enabled: Bool) -> StudySettingsSnapshot {
        StudySettingsSnapshot(autoplayAudio: false, lessonBatchSize: 5, undoButtonEnabled: true,
                              reviewAutoAdvance: enabled, lastSyncDate: nil)
    }

    private func session(
        settings: MockStudySettingsRepository? = nil,
        availability: OfflineStudyAvailability = .onlineOnly
    ) async throws -> ReviewSessionViewModel {
        let model = makeSession(settings: settings, availability: availability)
        await model.load()
        try #require(model.state == .ready)
        return model
    }

    private func makeSession(
        settings: MockStudySettingsRepository?, availability: OfflineStudyAvailability = .onlineOnly,
        connected: Bool = true
    ) -> ReviewSessionViewModel {
        let subject = SubjectSnapshot(
            id: 301, object: "vocabulary", characters: "本", slug: "book", level: 1,
            meanings: [.init(meaning: "Book", primary: true, acceptedAnswer: true),
                       .init(meaning: "Volume", primary: false, acceptedAnswer: true)],
            readings: [.init(reading: "ほん", primary: true, acceptedAnswer: true),
                       .init(reading: "もと", primary: false, acceptedAnswer: true)],
            auxiliaryMeanings: [.init(meaning: "Text", type: "whitelist")]
        )
        subjects.subjectsByID[301] = subject
        relations.subjectsByID[301] = subject
        materials.materialsBySubjectID[301] = StudyMaterialSnapshot(
            subjectID: 301, meaningNote: nil, readingNote: nil, meaningSynonyms: ["Novel"], updatedAt: now
        )
        repository.mockAssignments = [AssignmentSnapshot(
            id: 52, subjectID: 301, subjectType: .vocabulary, srsStage: 1, availableAt: now,
            unlockedAt: now, startedAt: now, passedAt: nil, burnedAt: nil, hidden: false
        )]
        repository.mockReview = Review(
            id: 1, object: "review", url: "", dataUpdatedAt: nil,
            data: ReviewData(createdAt: now, assignmentID: 52, subjectID: 301, spacedRepetitionSystemID: 1,
                             startingSRSStage: 1, endingSRSStage: 2, incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0)
        )
        let model = ReviewSessionViewModel(
            reviewSessionRepository: repository, subjectDetailRepository: subjects,
            subjectRelationsRepository: relations, studyMaterialRepository: materials,
            settingsRepository: settings ?? MockStudySettingsRepository(settings: preferences(enabled: true)),
            shufflesInitialQueue: false, offlineStudyAvailability: availability, now: { now }
        )
        if connected { model.updateReviewPath(reachable: true) }
        return model
    }

    @Test
    func defaultAndOldSnapshotsStayManualAndOptInSurvivesOtherChanges() throws {
        let suite = "ReviewAutoAdvanceTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = PreferencesManager(userDefaults: defaults, reviewAutoAdvanceOwner: "first")
        #expect(try store.loadStudySettingsSnapshot().reviewAutoAdvance == false)
        try store.saveStudySettingsSnapshot(preferences(enabled: true))
        try PreferencesManager(userDefaults: defaults).updateStudyNotificationsEnabled(true)
        let saved = try PreferencesManager(userDefaults: defaults, reviewAutoAdvanceOwner: "first")
            .loadStudySettingsSnapshot()
        #expect(saved.reviewAutoAdvance && saved.notificationsEnabled)
        let key = "studySettingsSnapshot.v1"
        let data = try #require(defaults.data(forKey: key))
        var old = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        old.removeValue(forKey: "reviewAutoAdvanceOwner")
        old["reviewAutoAdvance"] = true
        defaults.set(try JSONSerialization.data(withJSONObject: old), forKey: key)
        let legacy = try store.loadStudySettingsSnapshot()
        #expect(!legacy.reviewAutoAdvance && legacy.notificationsEnabled)
    }

    @Test
    func permissionRequiresTheVerifiedUserAndCurrentCredentialInOneStore() throws {
        let suite = "ReviewAutoAdvanceTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        func manifest(_ user: String, _ scope: String) throws -> Data {
            try JSONEncoder().encode(CachedAccountManifest(
                accountScope: scope, userIdentityHash: CachedAccountIdentityHasher.hash(user),
                successfulSyncAt: now, displaySnapshot: nil
            ))
        }
        func store(_ users: [String], _ scope: String?, _ data: Data?) -> PreferencesManager {
            PreferencesManager(userDefaults: defaults, reviewAutoAdvanceOwner: ReviewAutoAdvance.verifiedOwner(
                accountScope: scope, userIDs: users, manifestData: data
            ))
        }
        let original = try manifest("A", "first")
        let first = store(["A"], "first", original)
        try first.saveStudySettingsSnapshot(preferences(enabled: true))
        #expect(try store(["A"], "first", original).loadStudySettingsSnapshot().reviewAutoAdvance)

        let second = store(["B"], "second", try manifest("B", "second"))
        let replacement = store(["A"], "replacement", try manifest("A", "replacement"))
        let differentUser = store(["B"], "first", try manifest("B", "first"))
        for other in [second, replacement, differentUser, store([], nil, nil), store(["A"], "first", nil),
                      store(["A", "B"], "first", original), store(["B"], "first", original),
                      store(["A"], "replacement", original)] {
            #expect(try other.loadStudySettingsSnapshot() == preferences(enabled: false))
        }
        try second.saveStudySettingsSnapshot(preferences(enabled: true))
        #expect(try second.loadStudySettingsSnapshot().reviewAutoAdvance)
        #expect(try !first.loadStudySettingsSnapshot().reviewAutoAdvance)
    }

    @Test
    func enablingOnRetainedSessionOnlyAffectsFutureAnswers() async throws {
        let settings = MockStudySettingsRepository(settings: preferences(enabled: false))
        let model = try await session(settings: settings)
        model.userAnswer = "Book"
        await model.submitCurrentAnswer()
        #expect(model.phase == .feedback && model.autoAdvanceAttemptID == nil)
        await settings.saveStudySettings(preferences(enabled: true))
        await model.refreshFeedbackPreferences()
        #expect(model.autoAdvanceAttemptID == nil)
        await model.next()
        model.userAnswer = "ほん"
        await model.submitCurrentAnswer()
        let id = try #require(model.autoAdvanceAttemptID)
        await settings.saveStudySettings(preferences(enabled: false))
        await model.refreshFeedbackPreferences()
        await model.advanceAutomatically(attemptID: id)
        #expect(model.phase == .feedback && model.canUndo)
        #expect(repository.submitReviewCalls.isEmpty)
    }

    @Test
    func onlyFreshExactAnswersAdvanceAndThePairPostsOnce() async throws {
        let model = try await session()
        model.userAnswer = " book "
        await model.submitCurrentAnswer()
        await model.submitCurrentAnswer()
        let first = try #require(model.autoAdvanceAttemptID)
        #expect(model.canUndo && !model.autoAdvanceSendsReview)
        await model.advanceAutomatically(attemptID: first)
        try #require(model.prompt?.questionType == .reading)
        #expect(model.userAnswer.isEmpty && repository.submitReviewCalls.isEmpty)
        model.userAnswer = "ほn"
        await model.advanceAutomatically(attemptID: first)
        #expect(model.userAnswer == "ほn")
        await model.submitCurrentAnswer()
        let second = try #require(model.autoAdvanceAttemptID)
        #expect(model.userAnswer == "ほん" && model.autoAdvanceSendsReview)
        await model.advanceAutomatically(attemptID: first)
        #expect(model.autoAdvanceAttemptID == second && repository.submitReviewCalls.isEmpty)
        await model.advanceAutomatically(attemptID: second)
        await model.advanceAutomatically(attemptID: second)
        await model.next()
        #expect(model.state == .complete)
        #expect(repository.persistReviewAnswerAttemptCount == 2)
        #expect(repository.submitReviewCalls.count == 1)
        #expect(repository.acceptedMutationFinalizationAttemptCount == 1)
    }

    @Test(arguments: [ReviewPromptOrder.readingFirst, .meaningFirst])
    func prefetchedPairAdvancesTogetherButStopsOnAMissedCompanion(order: ReviewPromptOrder) async throws {
        let settings = MockStudySettingsRepository(settings: preferences(enabled: false))
        let model = makeSession(settings: settings)
        // Spaced mode would serve this other subject between the two sides of 本.
        repository.mockAssignments.append(AssignmentSnapshot(
            id: 53, subjectID: 302, subjectType: .radical, srsStage: 1, availableAt: now,
            unlockedAt: now, startedAt: now, passedAt: nil, burnedAt: nil, hidden: false
        ))
        relations.subjectsByID[302] = SubjectSnapshot(
            id: 302, object: "radical", characters: "一", slug: "ground", level: 1,
            meanings: [.init(meaning: "Ground", primary: true, acceptedAnswer: true)], readings: []
        )
        await model.prefetchIfNeeded()
        try #require(model.prompt?.questionType == .meaning && repository.reviewSessionSnapshot == nil)
        await settings.saveStudySettings(StudySettingsSnapshot(
            autoplayAudio: false, lessonBatchSize: 5, reviewPromptOrder: order, undoButtonEnabled: true,
            reviewCorrectAnswerVisible: false, reviewAutoAdvance: true, lastSyncDate: nil
        ))
        await model.refreshFeedbackPreferences()
        let first: ReviewSessionViewModel.QuestionType = order == .readingFirst ? .reading : .meaning
        try #require(model.currentSubject?.id == 301 && model.prompt?.questionType == first)
        #expect(!model.shouldShowCorrectAnswer && repository.startReviewSessionCallCount == 1)
        model.userAnswer = first == .reading ? "ほん" : "Book"
        await model.submitCurrentAnswer()
        let firstID = try #require(model.autoAdvanceAttemptID)
        await model.advanceAutomatically(attemptID: firstID)
        try #require(model.currentSubject?.id == 301 && model.prompt?.questionType == first.opposite)
        #expect(repository.submitReviewCalls.isEmpty)

        model.userAnswer = first == .reading ? "Zebra" : "さかな"
        await model.submitCurrentAnswer()
        await model.advanceAutomatically(attemptID: firstID)
        try #require(model.phase == .feedback && model.lastAnswerCorrect == false)
        #expect(model.autoAdvanceAttemptID == nil && repository.submitReviewCalls.isEmpty)
        await model.undo()
        model.userAnswer = first == .reading ? "Book" : "ほん"
        await model.submitCurrentAnswer()
        let secondID = try #require(model.autoAdvanceAttemptID)
        await model.advanceAutomatically(attemptID: secondID)
        await model.advanceAutomatically(attemptID: secondID)
        #expect(repository.submitReviewCalls.map(\.assignmentId) == [52])
        #expect(model.currentSubject?.id == 302 && model.remainingQuestionCount == 1)
    }

    @Test
    func exactMatchInBothDomainsRequiresConfirmation() {
        let subject = SubjectSnapshot(
            id: 1, object: "vocabulary", characters: "部屋", slug: "room", level: 1,
            meanings: [.init(meaning: "へや", primary: true, acceptedAnswer: true)],
            readings: [.init(reading: "へや", primary: true, acceptedAnswer: true)]
        )
        for kind in [AnswerChecker.QuestionKind.meaning, .reading] {
            let result = AnswerChecker.evaluate("へや", for: subject, questionKind: kind)
            #expect(result == .correct)
            #expect(ReviewAutoAdvance.isExactPrimaryAnswer(
                "へや", evaluation: result, subject: subject, kind: kind
            ) == false)
        }
    }

    @Test(arguments: ["Bokk", "Volume", "B.ook", "Book!", "Text", "Novel", "Zebra", "ほん"])
    func alternateOrInexactFeedbackKeepsItsOriginalGrade(answer: String) async throws {
        let model = try await session()
        model.userAnswer = answer
        await model.submitCurrentAnswer()
        if answer == "ほん" {
            #expect(model.answerCorrection == .questionKind)
            #expect(model.attemptHistory.isEmpty)
        } else {
            #expect(model.phase == .feedback && model.canUndo)
            #expect(model.lastAnswerCorrect == (answer != "Zebra"))
        }
        #expect(model.autoAdvanceAttemptID == nil && repository.submitReviewCalls.isEmpty)
    }

    @Test
    func alternateReadingAndUndoRequireAFreshAttempt() async throws {
        let model = try await session()
        model.userAnswer = "Book"
        await model.submitCurrentAnswer()
        let first = try #require(model.autoAdvanceAttemptID)
        await model.next()
        await model.advanceAutomatically(attemptID: first)
        model.userAnswer = "もと"
        await model.submitCurrentAnswer()
        #expect(model.lastAnswerCorrect == true && model.autoAdvanceAttemptID == nil)
        await model.undo()
        model.userAnswer = "ほん"
        await model.submitCurrentAnswer()
        let undone = try #require(model.autoAdvanceAttemptID)
        await model.undo()
        model.userAnswer = "ほ"
        await model.advanceAutomatically(attemptID: undone)
        #expect(model.phase == .answering && model.userAnswer == "ほ")
        #expect(repository.submitReviewCalls.isEmpty && repository.reviewMutations.isEmpty)
    }

    @Test
    func cancellationDuringSaveAndRestoredFeedbackStayManual() async throws {
        let model = try await session()
        repository.beforeHalfCompletionCount = { await model.cancelAutoAdvance() }
        model.userAnswer = "Book"
        await model.submitCurrentAnswer()
        repository.beforeHalfCompletionCount = nil
        #expect(model.phase == .feedback && model.autoAdvanceAttemptID == nil)
        await model.next()
        model.userAnswer = "ほん"
        await model.submitCurrentAnswer()
        let id = try #require(model.autoAdvanceAttemptID)
        let restored = try await session()
        await restored.advanceAutomatically(attemptID: id)
        #expect(restored.phase == .feedback && restored.autoAdvanceAttemptID == nil)
        #expect(restored.canUndo && repository.submitReviewCalls.isEmpty)
    }

    @Test
    func retryAfterFailedSaveAndUncertainRecountNeedManualAction() async throws {
        let model = try await session()
        repository.persistReviewAnswerError = NetworkError.noConnection
        model.userAnswer = "Book"
        await model.submitCurrentAnswer()
        #expect(model.submissionError != nil && model.autoAdvanceAttemptID == nil)
        repository.persistReviewAnswerError = nil
        await model.submitCurrentAnswer()
        #expect(model.phase == .feedback && model.autoAdvanceAttemptID == nil)
        await model.next()
        repository.countHalfCompletionsError = NetworkError.noConnection
        model.userAnswer = "ほん"
        await model.submitCurrentAnswer()
        #expect(model.sessionPersistenceNotice != nil && model.autoAdvanceAttemptID == nil)
        #expect(repository.submitReviewCalls.isEmpty)
    }

    @Test
    func offlineAndClosedAccountCannotAdvance() async throws {
        let model = try await session(availability: .enabled)
        model.updateOfflineSyncConnection(reachable: false, authorizeCompletionDuringOutage: { { 1 } })
        model.userAnswer = "Book"
        await model.submitCurrentAnswer()
        #expect(model.phase == .feedback && model.autoAdvanceAttemptID == nil)
        await model.undo()
        let online = try await session()
        online.userAnswer = "Book"
        await online.submitCurrentAnswer()
        let id = try #require(online.autoAdvanceAttemptID)
        _ = await online.cancelAndDrainAccountEffects()
        await online.advanceAutomatically(attemptID: id)
        #expect(online.phase == .feedback && online.autoAdvanceAttemptID == nil)
        #expect(repository.submitReviewCalls.isEmpty)
    }

    @Test
    func onlineOnlyDisconnectCancelsSubmissionEvenAfterRapidReconnect() async throws {
        let model = try await session()
        model.userAnswer = "Book"
        await model.submitCurrentAnswer()
        let first = try #require(model.autoAdvanceAttemptID)
        await model.advanceAutomatically(attemptID: first)
        model.userAnswer = "ほん"
        await model.submitCurrentAnswer()
        let pending = try #require(model.autoAdvanceAttemptID)
        try #require(model.autoAdvanceSendsReview)
        model.updateReviewPath(reachable: false)
        model.updateReviewPath(reachable: true)
        await model.advanceAutomatically(attemptID: pending)
        #expect(model.phase == .feedback && model.canUndo && model.autoAdvanceAttemptID == nil)
        #expect(repository.prepareReviewMutationCallCount == 0 && repository.submitReviewCalls.isEmpty)
        await model.next()
        #expect(model.state == .complete && repository.submitReviewCalls.count == 1)
    }

    @Test
    func onlineOnlyWaitsForAPathAndCancelsDuringPreparation() async throws {
        let model = makeSession(settings: nil, connected: false)
        await model.load()
        model.userAnswer = "Book"
        await model.submitCurrentAnswer()
        #expect(model.phase == .feedback && model.autoAdvanceAttemptID == nil)
        await model.next()
        model.updateReviewPath(reachable: true)
        model.userAnswer = "ほん"
        await model.submitCurrentAnswer()
        let id = try #require(model.autoAdvanceAttemptID)
        repository.beforeSaveReviewSession = { await model.updateReviewPath(reachable: false) }
        await model.advanceAutomatically(attemptID: id)
        repository.beforeSaveReviewSession = nil
        #expect(repository.reviewMutations[52]?.phase == .prepared)
        #expect(repository.submitReviewCalls.isEmpty && model.canUndo)
        await model.undo()
        #expect(model.phase == .answering && repository.reviewMutations.isEmpty)
    }

    @Test
    func departureWhilePreparingSubmissionLeavesUndoAvailableWithoutPosting() async throws {
        let model = try await session()
        model.userAnswer = "Book"
        await model.submitCurrentAnswer()
        await model.next()
        model.userAnswer = "ほん"
        await model.submitCurrentAnswer()
        let id = try #require(model.autoAdvanceAttemptID)
        repository.beforeSaveReviewSession = { await model.cancelAutoAdvance() }
        await model.advanceAutomatically(attemptID: id)
        repository.beforeSaveReviewSession = nil
        #expect(repository.reviewMutations[52]?.phase == .prepared)
        #expect(repository.submitReviewCalls.isEmpty && model.canUndo)
        await model.undo()
        #expect(model.phase == .answering && repository.reviewMutations.isEmpty)
        #expect(repository.submitReviewCalls.isEmpty)
    }

    @Test
    func uncertainResponseNeverRestartsCountdownOrPostsAgain() async throws {
        let model = try await session()
        model.userAnswer = "Book"
        await model.submitCurrentAnswer()
        await model.next()
        model.userAnswer = "ほん"
        await model.submitCurrentAnswer()
        let id = try #require(model.autoAdvanceAttemptID)
        repository.submitReviewError = NetworkError.noConnection
        await model.advanceAutomatically(attemptID: id)
        guard case .reconciliationRequired = model.state else {
            Issue.record("Expected explicit status recovery after a lost response")
            return
        }
        await model.advanceAutomatically(attemptID: id)
        #expect(model.autoAdvanceAttemptID == nil)
        #expect(repository.submitReviewCalls.count == 1)
        #expect(repository.reviewMutations[52]?.phase == .reconciliationRequired)
    }
}
