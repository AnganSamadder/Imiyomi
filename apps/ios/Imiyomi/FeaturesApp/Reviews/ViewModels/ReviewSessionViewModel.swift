import Combine
import Foundation
import SwiftUI
import WaniKaniCore

typealias OfflineReviewAuthorization = @MainActor () throws -> Int

/// The algorithm and state are persisted together by the session format.
/// Keep this sequence stable so a resumed session makes the same future draws.
private struct ReviewQueueRandomGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58476D1CE4E5B9
        value = (value ^ (value >> 27)) &* 0x94D049BB133111EB
        return value ^ (value >> 31)
    }

    mutating func index(upperBound: Int) -> Int {
        precondition(upperBound > 0)
        guard upperBound > 1 else { return 0 }
        let bound = UInt64(upperBound)
        let threshold = (0 &- bound) % bound
        var value = next()
        while value < threshold { value = next() }
        return Int(value % bound)
    }
}

@MainActor
final class ReviewSessionViewModel: ObservableObject {

    // MARK: - Types

    enum State: Equatable {
        case idle, loading, ready, empty, complete
        case pendingSubmission(String)
        case reconciliationRequired(String)
        case failed(String)
    }

    enum QueuePolicy: String {
        case normal
        case finishPendingOnly
    }

    enum ReviewPhase: String, Equatable {
        case answering
        case feedback
    }

    enum QuestionType: String {
        case meaning = "Meaning"
        case reading = "Reading"

        var opposite: QuestionType {
            self == .meaning ? .reading : .meaning
        }
    }

    enum AnswerCorrection: Equatable {
        case questionKind
        case blacklistedMeaning
        case retryGuidance
    }

    struct Prompt: Equatable {
        let subjectCharacters: String
        let subjectMeaning: String
        let questionType: QuestionType
        let subjectType: String

        var subjectLabel: String { subjectType.replacingOccurrences(of: "_", with: " ").capitalized }
        var compactSubjectLabel: String { subjectType == "kana_vocabulary" ? "Kana" : subjectLabel }
        var placeholder: String { questionType == .meaning ? "Enter meaning" : "Enter reading" }
    }

    struct ReviewAttemptRecord: Identifiable {
        let id: UUID
        let assignmentID: Int
        let subject: SubjectSnapshot
        let characters: String
        let subjectMeaning: String
        let questionType: QuestionType
        let userAnswer: String
        let wasCorrect: Bool
        let timestamp: Date
        var startingSRSStage: Int?
        var endingSRSStage: Int?

        init(
            id: UUID = UUID(),
            assignmentID: Int,
            subject: SubjectSnapshot,
            characters: String,
            subjectMeaning: String,
            questionType: QuestionType,
            userAnswer: String,
            wasCorrect: Bool,
            timestamp: Date,
            startingSRSStage: Int?,
            endingSRSStage: Int?
        ) {
            self.id = id
            self.assignmentID = assignmentID
            self.subject = subject
            self.characters = characters
            self.subjectMeaning = subjectMeaning
            self.questionType = questionType
            self.userAnswer = userAnswer
            self.wasCorrect = wasCorrect
            self.timestamp = timestamp
            self.startingSRSStage = startingSRSStage
            self.endingSRSStage = endingSRSStage
        }

        var srsTransitionText: String? {
            guard let startingSRSStage, let endingSRSStage else { return nil }
            return "\(Self.srsStageName(startingSRSStage)) → \(Self.srsStageName(endingSRSStage))"
        }

        fileprivate static func srsStageName(_ stage: Int) -> String {
            switch stage {
            case 0: return "Initiate"
            case 1: return "Apprentice I"
            case 2: return "Apprentice II"
            case 3: return "Apprentice III"
            case 4: return "Apprentice IV"
            case 5: return "Guru I"
            case 6: return "Guru II"
            case 7: return "Master"
            case 8: return "Enlightened"
            case 9: return "Burned"
            default: return "Stage \(stage)"
            }
        }
    }

    struct CooldownLastAnswer: Identifiable, Equatable {
        let id: UUID
        let assignmentID: Int
        let subjectID: Int
        let characters: String
        let subjectMeaning: String
        let questionType: QuestionType
        let userAnswer: String
        let wasCorrect: Bool
        let timestamp: Date
        let startingSRSStage: Int?
        let endingSRSStage: Int?

        var srsTransitionText: String? {
            guard let startingSRSStage, let endingSRSStage else { return nil }
            return "\(ReviewAttemptRecord.srsStageName(startingSRSStage)) → "
                + ReviewAttemptRecord.srsStageName(endingSRSStage)
        }
    }

    struct CooldownAnswerContext: Equatable {
        let userAnswer: String
        let wasCorrect: Bool
        let feedbackHint: String?
        let queuedPromptCount: Int
        let isWrapUpEnabled: Bool
        let wrapUpRemainingCount: Int
    }

    private struct CooldownContextProvider {
        func context(
            from snapshot: ReviewSessionSnapshot,
            pending: PendingReviewSnapshot,
            mutation: ReviewMutationSnapshot
        ) -> (
            prompt: Prompt?,
            answerContext: CooldownAnswerContext?,
            lastAnswers: [CooldownLastAnswer]
        ) {
            let lastAnswers = snapshot.attemptHistory.compactMap { attempt -> CooldownLastAnswer? in
                guard let questionType = QuestionType(rawValue: attempt.questionType) else {
                    return nil
                }
                return CooldownLastAnswer(
                    id: attempt.id,
                    assignmentID: attempt.assignmentID,
                    subjectID: attempt.subjectID,
                    characters: attempt.characters,
                    subjectMeaning: attempt.subjectMeaning,
                    questionType: questionType,
                    userAnswer: attempt.userAnswer,
                    wasCorrect: attempt.wasCorrect,
                    timestamp: attempt.timestamp,
                    startingSRSStage: attempt.startingSRSStage,
                    endingSRSStage: attempt.endingSRSStage
                )
            }

            guard let currentItem = snapshot.currentItem,
                  currentItem.assignmentID == pending.assignmentID,
                  currentItem.assignmentID == mutation.payload.assignmentID,
                  currentItem.subjectID == pending.subjectID,
                  currentItem.subjectID == mutation.payload.subjectID,
                  currentItem.subjectType == pending.subjectType,
                  currentItem.subjectType == mutation.payload.subjectType,
                  let questionType = QuestionType(rawValue: currentItem.questionType),
                  let matchingAttempt = lastAnswers.last(where: {
                      $0.assignmentID == currentItem.assignmentID &&
                          $0.subjectID == currentItem.subjectID &&
                          $0.questionType == questionType
                  }),
                  matchingAttempt.timestamp == pending.updatedAt else {
                return (nil, nil, lastAnswers)
            }

            let prompt = Prompt(
                subjectCharacters: matchingAttempt.characters,
                subjectMeaning: matchingAttempt.subjectMeaning,
                questionType: questionType,
                subjectType: currentItem.subjectType
            )
            guard snapshot.phase == ReviewPhase.feedback.rawValue,
                  snapshot.userAnswer == matchingAttempt.userAnswer,
                  snapshot.lastAnswerCorrect == matchingAttempt.wasCorrect,
                  Self.isValidGradedFeedbackHint(
                      snapshot.answerFeedbackHint,
                      wasCorrect: matchingAttempt.wasCorrect,
                      questionType: matchingAttempt.questionType
                  ),
                  Self.isValidWrapUpBoundary(
                      enabled: snapshot.isWrapUpEnabled,
                      remainingCount: snapshot.wrapUpRemainingCount,
                      batchSize: snapshot.wrapUpAssignmentIDs?.count ?? 10
                  ) else {
                return (prompt, nil, lastAnswers)
            }

            let queuedPromptCount = snapshot.unseenQueue.count
                + snapshot.activeQueue.count
                + (snapshot.currentItem == nil ? 0 : 1)
            return (
                prompt,
                CooldownAnswerContext(
                    userAnswer: snapshot.userAnswer,
                    wasCorrect: matchingAttempt.wasCorrect,
                    feedbackHint: snapshot.answerFeedbackHint,
                    queuedPromptCount: queuedPromptCount,
                    isWrapUpEnabled: snapshot.isWrapUpEnabled,
                    wrapUpRemainingCount: snapshot.wrapUpRemainingCount
                ),
                lastAnswers
            )
        }

        private static func isValidGradedFeedbackHint(
            _ hint: String?,
            wasCorrect: Bool,
            questionType: QuestionType
        ) -> Bool {
            guard let hint else { return true }
            if wasCorrect {
                return questionType == .meaning && hint == ReviewSessionViewModel.meaningTypoHint
            }
            switch questionType {
            case .meaning:
                return hint == ReviewSessionViewModel.blacklistedMeaningHint
                    || hint == ReviewSessionViewModel.verbPrefixMissingHint
            case .reading:
                return hint == ReviewSessionViewModel.smallKanaMismatchHint
                    || hint == ReviewSessionViewModel.legacySmallKanaMismatchHint
            }
        }

        private static func isValidWrapUpBoundary(
            enabled: Bool,
            remainingCount: Int,
            batchSize: Int
        ) -> Bool {
            enabled ? (1...max(10, batchSize)).contains(remainingCount) : remainingCount == 0
        }
    }

    struct CompletionSummary: Equatable {
        let answers: Int
        let correct: Int
        let incorrect: Int
        let subjectsReviewed: Int
    }

    /// Stable deduplication key for the active map.
    struct PromptKey: Hashable {
        let assignmentID: Int
        let questionType: QuestionType
    }

    private struct QueueItem {
        let assignment: AssignmentSnapshot
        let subject: SubjectSnapshot
        let questionType: QuestionType
        let readyAtStep: Int   // Int.min = always ready (unseen); stepCount+TTL = delayed

        var promptKey: PromptKey { PromptKey(assignmentID: assignment.id, questionType: questionType) }
    }

    private struct FreshQueue {
        var setup: ReviewSessionSetup
        let sessions: [Int: SessionItem]
        var excluded: [Int: QueueItem] = [:]
        var firstBeforeSwap: PromptKey?
    }

    private struct ActiveMutation {
        let key: PromptKey
        let previousItem: QueueItem?
        let hadPersistedEntry: Bool
    }

    private struct RemovedUnseenItem {
        let index: Int
        let item: QueueItem
    }

    private struct FeedbackProjection {
        let isCorrect: Bool
        let hint: String?
    }

    private enum PromptSource: String {
        case unseen
        case active
    }

    private struct SessionItem {
        let assignmentID: Int
        let subjectID: Int
        let subjectType: String
        var incorrectMeaningAnswers: Int
        var incorrectReadingAnswers: Int
        var meaningCorrect: Bool
        var readingCorrect: Bool
        let hasReadings: Bool
        var pendingUpdatedAt: Date?

        var isComplete: Bool { meaningCorrect && (readingCorrect || !hasReadings) }
    }

    private struct UndoCheckpoint {
        let previousPrompt: Prompt
        let previousSessionItem: SessionItem
        let restoredQueueItem: QueueItem
        let previousAttemptCount: Int
        let wasComplete: Bool
        let previousStepCount: Int
        let previousPromptSource: PromptSource?
        let restoreServedActivePersistence: Bool
        /// Active-map mutations performed while handling submit.
        let activeMutations: [ActiveMutation]
        /// Items and exact positions removed from unseenQueue.
        let removedUnseenItems: [RemovedUnseenItem]
        /// Exact active-ready order before answer handling refreshed any keys.
        let previousReadyOrder: [PromptKey]?
        /// Exact delayed insertion order before answer handling refreshed keys.
        let previousDelayedOrder: [PromptKey]?
    }

    private struct UndoPersistenceProjection {
        let pendingProgress: ReviewPendingProgressMutation
        let activeQueueUpserts: [ActiveQueueItemSnapshot]
        let activeQueueDeletes: [ActiveQueueItemSnapshot]
        let preparedMutationToDelete: ReviewMutationSnapshot?
        let sessionSnapshot: ReviewSessionSnapshot
        let pendingHalfCompletionCount: Int
    }

    private enum VisibleSessionPersistenceOperation: Sendable {
        case save(ReviewSessionSnapshot)
        case clear
    }

    private enum VisibleSessionPersistenceOutcome: Sendable {
        case succeeded
        case failed(String)
    }

    // MARK: - Published State

    @Published private(set) var state: State = .idle
    @Published private(set) var isLoadingReviewSession = false
    @Published private(set) var prompt: Prompt?
    @Published private(set) var phase: ReviewPhase = .answering
    @Published private(set) var canUndo: Bool = false
    @Published private(set) var isStudyMaterialEditorSaving = false
    @Published private(set) var attemptHistory: [ReviewAttemptRecord] = []
    @Published private(set) var cooldownAnswerContext: CooldownAnswerContext?
    @Published private(set) var cooldownLastAnswers: [CooldownLastAnswer] = []
    @Published private(set) var navigateToTab: AppRoute? = nil
    @Published private(set) var isSubmitting = false
    @Published private(set) var lastAnswerCorrect: Bool? = nil
    @Published private(set) var answerFeedbackHint: String? = nil
    @Published private(set) var submissionError: String? = nil
    @Published private(set) var sessionPersistenceNotice: String? = nil
    @Published private(set) var retryAvailableAt: Date? = nil
    @Published private(set) var loadUnavailableReason: String? = nil
    @Published private(set) var isClearingSessionForNavigation = false
    @Published private(set) var currentSubject: SubjectSnapshot?
    @Published private(set) var isArchivingStaleWork = false
    @Published private(set) var archivedReviewWork: [ReviewRecoveryQuarantine] = []
    @Published private(set) var savedOfflineReviewWork: [OfflineReviewCompletion] = []
    @Published private(set) var archiveReadError: String?
    let offlineStudyAvailability: OfflineStudyAvailability
    @Published private(set) var isReviewingOffline = false
    @Published private(set) var offlineReviewsSaved = 0
    @Published private(set) var offlineSyncMessage: String?
    @Published private(set) var offersNewSessionForReleasedReviews = false
    private var offlineSyncTask: Task<Void, Never>?
    private var canReachOfflineSync = false
    private var waitingOfflineAssignmentIDs: Set<Int> = []
    private var offlineAuthorization: OfflineReviewAuthorization?
    private var authorizeCompletionDuringOutage: (@MainActor () throws -> OfflineReviewAuthorization)?
    private var offlineSynonyms: [Int: [String]] = [:]
    private var outageSynonyms: [Int: [String]]?
    private var offlineCompletionAttemptIDs: Set<UUID> = []

    var offlineReviewStatusText: String {
        if canReachOfflineSync, let offlineSyncMessage { return offlineSyncMessage }
        return offlineReviewsSaved == 0 ? "Offline reviews sync when you reconnect" :
            "Offline · \(offlineReviewsSaved) saved on this device"
    }

    func visibleHistoryRecords(_ records: [ReviewAttemptRecord]) -> [ReviewAttemptRecord] {
        guard isReviewingOffline else { return records }
        guard let maximumLevel = try? offlineAuthorization?() else { return [] }
        return records.filter { $0.subject.level <= maximumLevel }
    }

    func setOfflineReviewAuthorization(_ authorization: OfflineReviewAuthorization?) {
        guard offlineStudyAvailability == .enabled else { return }
        offlineAuthorization = authorization
        isReviewingOffline = authorization != nil
        outageSynonyms = nil
        archivedReviewWork = []
        savedOfflineReviewWork = []
    }

    func updateOfflineSyncConnection(
        reachable: Bool, authorizeCompletionDuringOutage: (@MainActor () throws -> OfflineReviewAuthorization)? = nil
    ) {
        guard offlineStudyAvailability == .enabled else { return }
        canReachOfflineSync = reachable
        self.authorizeCompletionDuringOutage = reachable ? nil : authorizeCompletionDuringOutage
        if self.authorizeCompletionDuringOutage == nil { outageSynonyms = nil }
        if reachable {
            startOfflineReviewSync()
        } else if !waitingOfflineAssignmentIDs.isEmpty {
            offlineSyncMessage = "Offline reviews are waiting for a connection."
        }
    }

    private func startOfflineReviewSync() {
        guard canReachOfflineSync, offlineSyncTask == nil,
              let lease = effectLifecycle.acquire(.offlineSync) else { return }
        offlineSyncTask = Task { [weak self] in
            guard let self else { return }
            defer {
                offlineSyncTask = nil
                effectLifecycle.release(lease)
            }
            do {
                let before = try await reviewSessionRepository.fetchOfflineReviewCompletions()
                    .filter { $0.syncStatus == .waiting }
                waitingOfflineAssignmentIDs = Set(before.map(\.interval.assignmentID))
                var pendingIDs = Set(before.map(\.id))
                guard !pendingIDs.isEmpty else { return }
                var notifiedSyncedIDs: Set<UUID> = []
                var retryDelay: TimeInterval = 2
                offlineSyncMessage = "Syncing offline reviews…"
                while canReachOfflineSync && !Task.isCancelled && effectLifecycle.isAcceptingEffects {
                    let retryAt: Date?
                    do {
                        retryAt = try await reviewSessionRepository.syncOfflineReviewBacklog(while: { [weak self] in
                            self?.canReachOfflineSync == true
                        })
                        retryDelay = 2
                    } catch let error as NetworkError where error == .noConnection || error.isServerError {
                        retryAt = now().addingTimeInterval(retryDelay)
                        retryDelay = min(60, retryDelay * 2)
                    }
                    let results = try await reviewSessionRepository.fetchOfflineReviewCompletions()
                    let outcomes = results.filter { pendingIDs.contains($0.id) }
                    let syncedIDs = Set(outcomes.filter { $0.syncStatus == .synced }.map(\.id))
                    if isReviewingOffline {
                        let visibleIDs = Set(savedOfflineReviewWork.map(\.id))
                        savedOfflineReviewWork = results.filter { visibleIDs.contains($0.id) }
                    } else {
                        savedOfflineReviewWork = results
                    }
                    if !syncedIDs.isSubset(of: notifiedSyncedIDs) {
                        notifiedSyncedIDs.formUnion(syncedIDs)
                        onConfirmedStudyChange?()
                    }
                    let waitingResults = results.filter { $0.syncStatus == .waiting }
                    waitingOfflineAssignmentIDs = Set(waitingResults.map(\.interval.assignmentID))
                    let waitingIDs = Set(waitingResults.map(\.id))
                    let newWork = waitingIDs.subtracting(pendingIDs)
                    pendingIDs.formUnion(newWork)
                    if let retryAt, canReachOfflineSync, !waitingIDs.isEmpty {
                        offlineSyncMessage = "Offline reviews will sync when WaniKani is ready."
                        try await Task.sleep(for: .seconds(max(1, retryAt.timeIntervalSince(now()))))
                        if canReachOfflineSync { offlineSyncMessage = "Syncing offline reviews…" }
                        continue
                    }
                    if !newWork.isEmpty {
                        continue
                    }
                    let synced = syncedIDs.count
                    let waiting = outcomes.filter { $0.syncStatus == .waiting }.count
                    let held = outcomes.count - synced - waiting
                    if held > 0 {
                        offlineSyncMessage = "\(synced) synced · \(held) kept in Saved Work"
                    } else if waiting > 0 {
                        offlineSyncMessage = "\(waiting) offline reviews waiting to sync"
                    } else {
                        offlineSyncMessage = "Offline reviews synced"
                    }
                    if !isReviewingOffline && state == .empty && waiting < outcomes.count {
                        await load(restoreSavedSession: false)
                    }
                    return
                }
                offlineSyncMessage = "Offline reviews are waiting for a connection."
            } catch is CancellationError {
                offlineSyncMessage = nil
            } catch {
                offlineSyncMessage = "Offline review sync paused. See Saved Work."
            }
        }
    }
    @Published private var staleRecoveryRequest: ReviewRecoveryQuarantineRequest?
    var staleReviewCount: Int { staleRecoveryRequest?.selectedAssignmentIDs.count ?? 0 }
    private var pendingHalfCompletionCountNotice: String?
    @Published private(set) var pendingHalfCompletionCount: Int = 0
    @Published private(set) var isWrapUpEnabled = false
    @Published private(set) var wrapUpRemainingCount = 0
    @Published private(set) var shouldAutoplayAudio = false
    @Published private(set) var pronunciationVoicePreference: PronunciationVoicePreference = .preferMasculine
    @Published private(set) var shouldDisplaySRSIndicator = true
    @Published private(set) var isUndoEnabled = true
    @Published private(set) var shouldShowCorrectAnswer = true
    @Published private(set) var reviewPresentationOrder: ReviewPresentationOrder = .shuffled
    @Published var userAnswer = ""
    @Published var timerModeEnabled: Bool = false

    // MARK: - Queue

    private var unseenQueue: [QueueItem] = []
    /// O(1) lookup/dedup/TTL-refresh map keyed by PromptKey.
    private var activeMap: [PromptKey: QueueItem] = [:]
    /// Wake buckets preserve insertion order among equal-step delayed peers.
    private var wakeBuckets: [Int: [PromptKey]] = [:]
    /// Items where readyAtStep <= stepCount — eligible for immediate selection.
    private var readyPool: [PromptKey] = []
    private var currentItem: QueueItem?
    private var currentItemSource: PromptSource?
    private var sessionItems: [Int: SessionItem] = [:]
    private var freshQueue: FreshQueue?
    @Published private(set) var sessionSize: ReviewSessionSizeSnapshot?
    private var wrapUpAssignmentIDs: Set<Int>?
    private var pendingCommit: PendingReviewSnapshot? = nil
    private var pendingMutation: ReviewMutationSnapshot? = nil
    private var undoCheckpoint: UndoCheckpoint? = nil
    private var isRetryingUndoPersistence = false
    private var loadTask: Task<Void, Never>? = nil
    private var loadFailurePreservesDurableSession = false
    private var visibleSessionPersistenceTail:
        Task<VisibleSessionPersistenceOutcome, Never>? = nil
    private var visibleSessionPersistenceGeneration = 0
    private var stepCount: Int = 0
    private var currentQueuePolicy: QueuePolicy = .normal
    private var hasClearedSessionForNavigation = false
    private var syncedStudyMaterialSubjectIDs: Set<Int> = []
    private var vocabularyReadingKanjiByID: [Int: SubjectSnapshot] = [:]
    private var requiresSessionReloadBeforePendingAction = false
    /// A local-only cooldown restore has not checked the remaining assignment intervals.
    private var intervalValidationDeadline: Date?
    private var quarantinedAttemptIDs: Set<UUID> = []
    private var needsQueueRebuildAfterQuarantine = false
    private var pendingActionRequiresIntervalCheck: Bool {
        intervalValidationDeadline != nil && pendingMutation?.phase != .accepted
    }

    // MARK: - Dependencies

    var onConfirmedStudyChange: (() -> Void)?
    private let reviewSessionRepository: ReviewSessionRepositoryProtocol
    private let subjectDetailRepository: SubjectDetailRepositoryProtocol
    private let subjectRelationsRepository: SubjectRelationsRepositoryProtocol
    private let studyMaterialRepository: StudyMaterialRepositoryProtocol
    private let settingsRepository: SettingsRepositoryProtocol?
    private let shufflesInitialQueue: Bool
    private var pronunciationRandomOffset = Int.random(in: 0...Int.max)
    private var queueRandomGenerator: ReviewQueueRandomGenerator
    private let now: () -> Date
    private let studyNow: () -> Date
    private let effectLifecycle: ReviewSessionEffectLifecycle
    private var accountEffectClosureObservation: AnyCancellable?
    private let cooldownContextProvider = CooldownContextProvider()
    let reviewTTL: Int

    init(
        reviewSessionRepository: ReviewSessionRepositoryProtocol,
        subjectDetailRepository: SubjectDetailRepositoryProtocol,
        subjectRelationsRepository: SubjectRelationsRepositoryProtocol,
        studyMaterialRepository: StudyMaterialRepositoryProtocol,
        settingsRepository: SettingsRepositoryProtocol? = nil,
        reviewTTL: Int = 5,
        shufflesInitialQueue: Bool = true,
        queueRandomSeed: UInt64 = UInt64.random(in: UInt64.min...UInt64.max),
        effectLifecycle: ReviewSessionEffectLifecycle? = nil,
        offlineStudyAvailability: OfflineStudyAvailability = .production,
        studyNow: (() -> Date)? = nil,
        now: @escaping () -> Date = Date.init
    ) {
        self.reviewSessionRepository = reviewSessionRepository
        self.subjectDetailRepository = subjectDetailRepository
        self.subjectRelationsRepository = subjectRelationsRepository
        self.studyMaterialRepository = studyMaterialRepository
        self.settingsRepository = settingsRepository
        self.reviewTTL = reviewTTL
        self.shufflesInitialQueue = shufflesInitialQueue
        self.queueRandomGenerator = ReviewQueueRandomGenerator(state: queueRandomSeed)
        self.effectLifecycle = effectLifecycle ?? ReviewSessionEffectLifecycle()
        self.offlineStudyAvailability = offlineStudyAvailability
        self.now = now
        self.studyNow = studyNow ?? now
        accountEffectClosureObservation = self.effectLifecycle.observeClosure { [weak self] in
            self?.objectWillChange.send()
        }
    }

    func pendingPostIdentityReadback() -> ReviewPendingPostIdentityReadback {
        switch (pendingCommit, pendingMutation) {
        case (nil, nil):
            return .absent
        case let (.some(commit), .some(mutation)):
            let payload = mutation.payload
            guard payload.assignmentID == commit.assignmentID,
                  payload.subjectID == commit.subjectID,
                  payload.subjectType == commit.subjectType,
                  payload.incorrectMeaningAnswers == commit.incorrectMeaningAnswers,
                  payload.incorrectReadingAnswers == commit.incorrectReadingAnswers,
                  payload.createdAt == commit.updatedAt else {
                return .ambiguous
            }
            return .present(payload)
        case (.some, nil), (nil, .some):
            return .ambiguous
        }
    }

    var accountEffectGeneration: ReviewSessionEffectGeneration {
        effectLifecycle.snapshot().closedGeneration
    }

    var areAccountEffectsClosed: Bool { !effectLifecycle.isAcceptingEffects }

    func observeAccountEffectClosure(
        _ onClosed: @escaping @MainActor () -> Void
    ) -> AnyCancellable {
        effectLifecycle.observeClosure(onClosed)
    }

    func cancelAndDrainAccountEffects() async -> ReviewSessionEffectDrainSnapshot {
        await effectLifecycle.closeAcquisitionAndDrain { [self] in
            loadTask?.cancel()
            offlineSyncTask?.cancel()
            visibleSessionPersistenceTail?.cancel()
        }
    }

    /// Closes the exact lifecycle owned by this routed session and returns opaque
    /// Review-owned evidence for later binding by the root account-transition owner.
    func cancelAndDrainAccountEffectsWithProof() async -> ReviewSessionEffectDrainProof {
        await effectLifecycle.closeAcquisitionAndDrainWithProof { [self] in
            loadTask?.cancel()
            offlineSyncTask?.cancel()
            visibleSessionPersistenceTail?.cancel()
        }
    }

    // MARK: - Computed

    var remainingCount: Int {
        unseenQueue.count + activeMap.count + (currentItem == nil ? 0 : 1)
    }

    /// Unanswered prompts, excluding the graded prompt retained for feedback.
    /// Any retry is already represented in the active queue.
    var remainingQuestionCount: Int {
        unseenQueue.count + activeMap.count + (currentItem != nil && phase == .answering ? 1 : 0)
    }

    var detailsAvailable: Bool { phase == .feedback }

    // Earlier versions identify these corrections by the exact stored hint. Keep that
    // value for restoration and use the same visible wording as Extra Study.
    var answerFeedbackText: String? {
        guard let hint = answerFeedbackHint else { return nil }
        switch hint {
        case Self.meaningEnteredForReadingHint: return StudyContentLabels.readingCorrection
        case Self.readingEnteredForMeaningHint: return StudyContentLabels.meaningCorrection
        default: return hint
        }
    }

    /// Typed projection of the non-graded guidance that currently retains the
    /// prompt and answer. The durable session already stores the stable message,
    /// so this projection also restores without widening the snapshot schema.
    var answerCorrection: AnswerCorrection? {
        guard phase == .answering,
              lastAnswerCorrect == nil,
              let answerFeedbackHint else {
            return nil
        }
        if answerFeedbackHint == Self.blacklistedMeaningHint {
            return .blacklistedMeaning
        }
        if answerFeedbackHint == Self.meaningEnteredForReadingHint
            || answerFeedbackHint == Self.readingEnteredForMeaningHint {
            return .questionKind
        }
        if answerFeedbackHint == Self.smallKanaMismatchHint
            || answerFeedbackHint == Self.invalidReadingCharactersHint
            || answerFeedbackHint == Self.verbPrefixMissingHint
            || answerFeedbackHint == Self.kanjiReadingForVocabularyHint
            || answerFeedbackHint.hasPrefix(Self.alternateKanjiReadingHint) {
            return .retryGuidance
        }
        return nil
    }

    var feedbackActionTitle: String {
        if isSubmitting { return "Saving..." }
        guard pendingCommit != nil, !isReviewingOffline, authorizeCompletionDuringOutage == nil,
              !requiresSessionReloadBeforePendingAction, !pendingActionRequiresIntervalCheck,
              pendingMutation?.phase != .accepted, pendingMutation?.phase != .reconciliationRequired
        else { return "Next →" }
        return "Send to WaniKani"
    }

    var pendingSubmissionActionTitle: String {
        if requiresSessionReloadBeforePendingAction {
            return "Restore Session"
        }
        return switch pendingMutation?.phase {
        case .some(.accepted):
            "Finish on Device"
        case .some(.retryable):
            "Retry Submission"
        case .some(.prepared):
            "Submit Review"
        case .some(.reconciliationRequired), .none:
            "Check Status"
        }
    }

    var canContinuePastUnconfirmedReview: Bool {
        pendingMutation?.submissionDeferral == .unconfirmed && canSetAsideSubmission
    }

    var canContinuePastDeniedReview: Bool {
        guard case .pendingSubmission = state, !isReviewingOffline else { return false }
        return pendingMutation?.submissionDeferral == .denied && canSetAsideSubmission
    }

    private var canSetAsideSubmission: Bool {
        pendingCommit != nil && !requiresSessionReloadBeforePendingAction &&
            !isSubmitting && !isArchivingStaleWork && retrySecondsRemaining(at: now()) == 0
    }

    var pendingSubmissionNeedsConnection: Bool {
        isReviewingOffline && pendingMutation?.phase != .accepted
    }

    var presentationEffectsAllowed: Bool {
        effectLifecycle.isAcceptingEffects && state == .ready &&
            currentItem != nil &&
            retrySecondsRemaining(at: now()) == 0
    }

    var remotePresentationEffectsAllowed: Bool {
        presentationEffectsAllowed && !isReviewingOffline
    }

    var answerSubmissionActionTitle: String {
        if isSubmitting {
            return "Saving..."
        }
        if submissionError?.hasPrefix(Self.answerLookupErrorPrefix) == true {
            return "Retry Check"
        }
        return submissionError == nil ? "Submit" : "Retry Save"
    }

    var completionSummary: CompletionSummary {
        CompletionSummary(
            answers: attemptHistory.count,
            correct: attemptHistory.count(where: \.wasCorrect),
            incorrect: attemptHistory.count(where: { !$0.wasCorrect }),
            subjectsReviewed: Set(attemptHistory.map(\.assignmentID)).count
        )
    }

    /// Expanded details already reveal readings on feedback, regardless of the prompt or result.
    /// Keep manual playback separate from the correct-reading autoplay policy below.
    var isDetailsPronunciationAudioAvailable: Bool {
        presentationEffectsAllowed &&
            phase == .feedback &&
            PronunciationAudioSelector.playableRecordings(
                from: currentSubject?.pronunciationAudios ?? []
            ).isEmpty == false
    }

    var isPronunciationAudioAvailable: Bool {
        presentationEffectsAllowed &&
            phase == .feedback &&
            lastAnswerCorrect == true &&
            prompt?.questionType == .reading &&
            currentSubject?.object == "vocabulary" &&
            PronunciationAudioSelector.playableRecordings(
                from: currentSubject?.pronunciationAudios ?? []
            ).isEmpty == false
    }

    var pronunciationAudioURL: URL? {
        guard isPronunciationAudioAvailable,
              let subject = currentSubject,
              let audio = PronunciationAudioSelector.select(
                  from: subject.pronunciationAudios,
                  preference: pronunciationVoicePreference,
                  randomIndex: subject.id &+ pronunciationRandomOffset
              ) else {
            return nil
        }
        return URL(string: audio.url)
    }

    func retrySecondsRemaining(at date: Date = Date()) -> Int {
        guard let retryAvailableAt else { return 0 }
        return max(0, Int(ceil(retryAvailableAt.timeIntervalSince(date))))
    }

    func retryStatusMessage(fallback: String, at date: Date = Date()) -> String {
        if pendingMutation?.phase == .accepted {
            return fallback
        }
        guard retryAvailableAt != nil else { return fallback }
        let remaining = retrySecondsRemaining(at: date)
        if remaining > 0 {
            return "Rate limited. Retry available in \(remaining) \(remaining == 1 ? "second" : "seconds")."
        }
        return "Rate limit window cleared. Retry now."
    }

    func pendingSubmissionSecondsRemaining(at date: Date = Date()) -> Int {
        if requiresSessionReloadBeforePendingAction {
            return retrySecondsRemaining(at: date)
        }
        return pendingMutation?.phase == .accepted ? 0 : retrySecondsRemaining(at: date)
    }

    func canRetryLoad(at date: Date = Date()) -> Bool {
        !isArchivingStaleWork && loadUnavailableReason == nil && retrySecondsRemaining(at: date) == 0
    }

    func retryLoad() async {
        guard canRetryLoad(at: now()) else { return }
        await load()
    }

    func retrySubmission() async {
        guard canPerformPendingSubmissionAction(at: now()) else { return }
        if requiresSessionReloadBeforePendingAction || pendingActionRequiresIntervalCheck {
            await load()
        } else if isRetryingUndoPersistence {
            await undo()
        } else if case .reconciliationRequired = state {
            await checkSubmissionStatus()
        } else {
            await next()
        }
    }

    func appendKana(_ kana: String) {
        guard state == .ready,
              !isSubmitting,
              phase == .answering,
              prompt?.questionType == .reading else {
            return
        }

        // An explicit kana selection ends the pending romaji segment, unlike
        // merely opening/dismissing the chart. Keep ho+n + や as ほんや.
        userAnswer = RomajiKanaConverter.convert(userAnswer, targetScript: .hiragana) + kana
    }

    func deleteLastKana() {
        guard state == .ready,
              !isSubmitting,
              phase == .answering,
              prompt?.questionType == .reading,
              !userAnswer.isEmpty else {
            return
        }
        // Remove a whole grapheme, including any combining dakuten. The View
        // persists this edit through the same draft path as kana insertion.
        userAnswer.removeLast()
    }

    func returnToToday() async {
        await clearSessionAndNavigate(to: .dashboard)
    }

    func showExtraStudy() async {
        await clearSessionAndNavigate(to: .extraStudy)
    }

    private func clearSessionAndNavigate(to route: AppRoute) async {
        guard let effectLease = effectLifecycle.acquire(.navigationCleanup) else { return }
        defer { effectLifecycle.release(effectLease) }
        guard !isClearingSessionForNavigation else { return }
        if hasClearedSessionForNavigation {
            navigateToTab = route
            return
        }
        isClearingSessionForNavigation = true
        defer { isClearingSessionForNavigation = false }
        await waitForVisibleSessionPersistence()
        do {
            try await reviewSessionRepository.clearReviewSession()
            sessionPersistenceNotice = nil
            hasClearedSessionForNavigation = true
            navigateToTab = route
        } catch {
            sessionPersistenceNotice = "Review recovery data couldn’t be cleared. \(error.localizedDescription) Try again before leaving."
        }
    }

    // MARK: - Load

    var shouldLoadOnAppearance: Bool {
        state == .idle || (hasClearedSessionForNavigation && sessionSize != nil && !isReviewingOffline)
    }

    func load(
        policy: QueuePolicy = .normal,
        restoreSavedSession: Bool = true
    ) async {
        await load(policy: policy, restoreSavedSession: restoreSavedSession, prefetch: false)
    }

    private func load(policy: QueuePolicy, restoreSavedSession: Bool, prefetch: Bool) async {
        guard let effectLease = effectLifecycle.acquire(.load) else { return }
        defer { effectLifecycle.release(effectLease) }
        if let loadTask {
            await waitForLoadTask(loadTask)
            return
        }

        isLoadingReviewSession = true
        defer {
            loadTask = nil
            isLoadingReviewSession = false
        }
        let task = Task { [self] in
            await performLoad(
                policy: policy,
                restoreSavedSession: restoreSavedSession,
                prefetch: prefetch
            )
        }
        loadTask = task
        await waitForLoadTask(task)
    }

    private func waitForLoadTask(_ task: Task<Void, Never>) async {
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }

    func prefetchIfNeeded() async {
        guard state == .idle else { return }
        await load(policy: .normal, restoreSavedSession: true, prefetch: true)
    }

    /// Refresh local feedback preferences without rebuilding the active queue.
    func refreshFeedbackPreferences() async {
        guard let settingsRepository,
              let effectLease = effectLifecycle.acquire(.settings) else { return }
        defer { effectLifecycle.release(effectLease) }
        let settings = await settingsRepository.loadStudySettings()
        guard !Task.isCancelled else { return }
        shouldShowCorrectAnswer = settings.reviewCorrectAnswerVisible
    }

    private func performLoad(
        policy: QueuePolicy,
        restoreSavedSession: Bool,
        prefetch: Bool
    ) async {
        // A fresh load re-evaluates dependencies; a prior restriction is not durable state.
        loadUnavailableReason = nil
        staleRecoveryRequest = nil
        // Close the View-save boundary before clearing visible state. This
        // prevents an older draft save from landing after a relaunch load has
        // restored a cooldown or newer draft.
        loadFailurePreservesDurableSession = true
        await waitForVisibleSessionPersistence()
        guard !Task.isCancelled else {
            retryAvailableAt = nil
            state = .idle
            return
        }
        hasClearedSessionForNavigation = false
        currentQueuePolicy = policy
        freshQueue = nil
        sessionSize = nil
        state = .loading
        phase = .answering
        userAnswer = ""
        attemptHistory = []
        cooldownAnswerContext = nil
        cooldownLastAnswers = []
        canUndo = false
        pendingCommit = nil
        pendingMutation = nil
        answerFeedbackHint = nil
        submissionError = nil
        sessionPersistenceNotice = nil
        pendingHalfCompletionCountNotice = nil
        retryAvailableAt = nil
        isRetryingUndoPersistence = false
        requiresSessionReloadBeforePendingAction = false
        intervalValidationDeadline = nil
        quarantinedAttemptIDs = []
        needsQueueRebuildAfterQuarantine = false
        isWrapUpEnabled = false
        wrapUpAssignmentIDs = nil
        wrapUpRemainingCount = 0
        undoCheckpoint = nil
        navigateToTab = nil
        currentItem = nil
        currentItemSource = nil
        currentSubject = nil
        prompt = nil
        stepCount = 0
        syncedStudyMaterialSubjectIDs = []
        vocabularyReadingKanjiByID = [:]
        activeMap = [:]
        wakeBuckets = [:]
        readyPool = []

        if let settingsRepository {
            let settings = await settingsRepository.loadStudySettings()
            pronunciationVoicePreference = settings.pronunciationVoicePreference
            shouldAutoplayAudio = settings.reviewAudioAutoplay
            shouldDisplaySRSIndicator = settings.reviewSRSUpdateIndicator
            isUndoEnabled = settings.undoButtonEnabled
            shouldShowCorrectAnswer = settings.reviewCorrectAnswerVisible
            reviewPresentationOrder = settings.reviewPresentationOrder
        }

        var savedSession: ReviewSessionSnapshot?
        do {
            let maximumOfflineLevel = try offlineAuthorization?()
            // Read local recovery before any queue request. A prior 429 may
            // prohibit that request until the server's absolute reset boundary.
            savedSession = restoreSavedSession
                ? try await reviewSessionRepository.fetchReviewSession()
                : nil
            let hadSavedSession = savedSession != nil
            if let savedSession,
               !ReviewSessionSnapshot.isKnownVersion(savedSession.version) {
                loadFailurePreservesDurableSession = true
                state = .failed(
                    ReviewMutationError.unsupportedVersion(savedSession.version)
                        .localizedDescription
                )
                return
            }
            let validatedJournals = try await fetchValidatedRecoveryJournals()
            if let savedSession {
                try validateWrapUpRecoveryBoundary(
                    savedSession,
                    mutationByAssignment: validatedJournals.mutationByAssignment
                )
            }
            if !isReviewingOffline, let savedSession,
               let savedRetryAt = savedSession.retryAvailableAt,
               savedRetryAt > now() {
                retryAvailableAt = savedRetryAt
                if restorePendingRecoveryDuringCooldown(
                    from: savedSession,
                    journals: validatedJournals,
                    permitsFullSessionRestore:
                        savedSession.version == ReviewSessionSnapshot.currentVersion
                ) {
                    return
                }
                let remaining = max(1, retrySecondsRemaining(at: now()))
                loadFailurePreservesDurableSession = true
                state = .failed("Rate limited. Try again in \(remaining) seconds.")
                return
            }
            if let storedSession = savedSession,
               isQueueLoadFailureSnapshot(storedSession) {
                // A cold-start 429 has no actionable queue to restore. Once its
                // deadline clears, build a fresh queue instead of restoring the
                // marker as a permanent generic failure.
                savedSession = nil
            }

            let pendingByAssignment = validatedJournals.pendingByAssignment
            var mutationByAssignment = validatedJournals.mutationByAssignment

            // No durable recovery evidence may be pruned until its complete
            // mutation/pending identity has passed the fail-closed boundary.
            try Task.checkCancellation()
            let dueAssignments = try await reviewSessionRepository.startReviewSession()
            var deferred = try await reviewSessionRepository.fetchDeferredReviewCutoffs()
            let offlineCompletions = try await reviewSessionRepository.fetchOfflineReviewCompletions()
            offlineReviewsSaved = offlineCompletions.count
            offlineCompletionAttemptIDs = Set(offlineCompletions.map(\.id))
            var offlineSubjectIDs: Set<Int> = []
            if let maximumOfflineLevel {
                offlineSynonyms = try await studyMaterialRepository.fetchOfflineReviewSynonyms()
                let eligible = dueAssignments.map(\.subjectID).filter { offlineSynonyms[$0] != nil }
                let cached = try await subjectRelationsRepository.fetchCachedSubjectDetails(ids: eligible)
                offlineSubjectIDs = Set(cached.filter { $0.level <= maximumOfflineLevel }.map(\.id))
                guard try offlineAuthorization?() == maximumOfflineLevel else {
                    throw OfflineReferenceError.accessDenied
                }
                for completion in offlineCompletions {
                    guard let cutoff = completion.interval.availableAt else { continue }
                    let id = completion.interval.assignmentID
                    deferred[id] = max(deferred[id] ?? cutoff, cutoff)
                }
            }
            let availableAssignments = dueAssignments.filter { assignment in
                guard let cutoff = deferred[assignment.id] else { return true }
                return assignment.availableAt.map { $0 > cutoff } ?? false
            }
            let reservedOfflineIntervals = Set(offlineCompletions.filter {
                $0.syncStatus.reservesOriginalInterval
            }.map(\.interval))
            let releasedOfflineIntervals = Set(offlineCompletions.filter {
                $0.syncStatus == .unconfirmedReviewAvailable
            }.map(\.interval))
            func interval(of assignment: AssignmentSnapshot) -> ReviewRecoveryIntervalIdentity {
                .init(assignmentID: assignment.id, subjectID: assignment.subjectID,
                      subjectType: assignment.subjectType.rawValue, availableAt: assignment.availableAt,
                      srsStage: assignment.srsStage)
            }
            let assignments = isReviewingOffline
                ? availableAssignments.filter { offlineSubjectIDs.contains($0.subjectID) }
                : availableAssignments.filter { assignment in
                    if pendingByAssignment[assignment.id] != nil || mutationByAssignment[assignment.id] != nil {
                        return true
                    }
                    return !reservedOfflineIntervals.contains(interval(of: assignment))
                }
            if !isReviewingOffline, let savedSession, !releasedOfflineIntervals.isEmpty {
                let queuedIDs = Set((savedSession.unseenQueue + savedSession.activeQueue).map(\.assignmentID))
                offersNewSessionForReleasedReviews = assignments.contains {
                    $0.id != savedSession.currentItem?.assignmentID && !queuedIDs.contains($0.id) &&
                        releasedOfflineIntervals.contains(interval(of: $0))
                }
            } else if !isReviewingOffline {
                offersNewSessionForReleasedReviews = false
            }
            if isReviewingOffline, assignments.count != availableAssignments.count {
                let missing = Set(availableAssignments.map(\.id)).subtracting(assignments.map(\.id))
                let queued = (savedSession?.unseenQueue ?? []) + (savedSession?.activeQueue ?? [])
                if queued.contains(where: { missing.contains($0.assignmentID) }) ||
                    savedSession?.currentItem.map({ missing.contains($0.assignmentID) }) == true ||
                    !missing.isDisjoint(with: pendingByAssignment.keys) {
                    state = .failed("Reconnect to restore reviews whose grading data isn’t available offline.")
                    return
                }
            }
            let assignmentIDs = Set(assignments.map(\.id))

            // A mode change builds a replacement session while leaving the
            // current recovery snapshot durable. The first successful snapshot
            // in the new mode replaces it; a failed or interrupted load keeps
            // the exact prior prompt, draft, and queue available on relaunch.

            // Legacy complete pending rows are upgraded to a frozen local mutation,
            // but launch never performs a POST.
            let completedPendingReviews = pendingByAssignment.values
                .filter(\.isComplete)
                .sorted { $0.updatedAt < $1.updatedAt }
            var legacyUnknownMutations: [ReviewMutationSnapshot] = []
            for pending in completedPendingReviews {
                let belongsToCurrentSession = savedSession?.version == ReviewSessionSnapshot.currentVersion &&
                    savedSession?.pendingCommitAssignmentID == pending.assignmentID
                if mutationByAssignment[pending.assignmentID] == nil, !belongsToCurrentSession {
                    // Historical transport is unknown from the first durable write.
                    // A crash or save failure must never leave a POSTable prepared row.
                    let legacyUnknown = ReviewMutationSnapshot(
                        payload: ReviewMutationPayload(
                            assignmentID: pending.assignmentID,
                            subjectID: pending.subjectID,
                            subjectType: pending.subjectType,
                            incorrectMeaningAnswers: pending.incorrectMeaningAnswers,
                            incorrectReadingAnswers: pending.incorrectReadingAnswers,
                            createdAt: pending.updatedAt
                        ),
                        phase: .reconciliationRequired,
                        statusMessage: "This completed review predates safe submission tracking. Its server status must remain uncertain, so it will not be sent automatically.",
                        updatedAt: now()
                    )
                    legacyUnknownMutations.append(legacyUnknown)
                    mutationByAssignment[pending.assignmentID] = legacyUnknown
                }
            }

            if let savedSession {
                try validateWrapUpRecoveryBoundary(savedSession, mutationByAssignment: mutationByAssignment)
            }
            let staleIDs = recoveryIntervalMismatches(
                assignments: availableAssignments,
                savedSession: savedSession,
                pendingByAssignment: pendingByAssignment,
                mutationByAssignment: mutationByAssignment
            )
            if let firstStaleID = staleIDs.sorted().first {
                let active = try await reviewSessionRepository.fetchActiveQueueItems()
                try Task.checkCancellation()
                do {
                    staleRecoveryRequest = try makeStaleRecoveryRequest(
                        staleIDs: staleIDs, assignments: assignments, savedSession: savedSession,
                        journals: validatedJournals, active: active
                    )
                } catch {
                    sessionPersistenceNotice = "Saved work cannot be archived safely. \(error.localizedDescription)"
                }
                throw ReviewSessionRestorationError.changedAssignmentInterval(firstStaleID)
            }
            for mutation in legacyUnknownMutations {
                try await reviewSessionRepository.saveReviewMutation(mutation)
            }
            if !isReviewingOffline {
                try await reviewSessionRepository.pruneActiveQueue(validAssignmentIDs: assignmentIDs)
            }

            let recoveredMutationPairs = mutationByAssignment.values
                .sorted(by: { $0.payload.createdAt < $1.payload.createdAt })
                .compactMap { mutation -> (ReviewMutationSnapshot, PendingReviewSnapshot)? in
                    guard let pending = pendingByAssignment[mutation.payload.assignmentID] else {
                        return nil
                    }
                    return (mutation, pending)
                }
            if assignments.isEmpty && completedPendingReviews.isEmpty && savedSession == nil {
                if isReviewingOffline && dueAssignments.contains(where: { !offlineSubjectIDs.contains($0.subjectID) }) {
                    state = .failed("Connect to WaniKani to prepare more reviews for offline use.")
                    return
                }
                state = .empty
                pendingHalfCompletionCount = 0
                await persistVisibleSession()
                loadFailurePreservesDurableSession = false
                return
            }

            let savedSubjectIDs: [Int]
            if let savedSession {
                savedSubjectIDs = savedSession.unseenQueue.map(\.subjectID) +
                    savedSession.activeQueue.map(\.subjectID) +
                    (savedSession.currentItem.map { [$0.subjectID] } ?? []) +
                    savedSession.sessionItems.map(\.subjectID) +
                    savedSession.attemptHistory.map(\.subjectID)
            } else {
                savedSubjectIDs = []
            }
            let recoverySubjectIDs: [Int] = pendingByAssignment.values.map(\.subjectID) +
                mutationByAssignment.values.map(\.payload.subjectID)
            let requiredSubjectIDs = uniqueInOrder(
                assignments.map(\.subjectID) + savedSubjectIDs + recoverySubjectIDs
            )
            let fetchedSubjects: [SubjectSnapshot]
            if isReviewingOffline {
                fetchedSubjects = try await subjectRelationsRepository.fetchCachedSubjectDetails(ids: requiredSubjectIDs)
                    .filter { $0.level <= (maximumOfflineLevel ?? 0) }
            } else {
                try? await syncStudyMaterialsAndRecord(subjectIDs: requiredSubjectIDs)
                fetchedSubjects = try await subjectRelationsRepository.fetchSubjectDetails(ids: requiredSubjectIDs)
            }
            var subjectsByID: [Int: SubjectSnapshot] = Dictionary(
                uniqueKeysWithValues: fetchedSubjects.map { ($0.id, $0) }
            )
            for subjectID in requiredSubjectIDs where subjectsByID[subjectID] == nil && !isReviewingOffline {
                if let fallback = try await subjectDetailRepository.fetchSubjectDetail(id: subjectID),
                   fallback.id == subjectID {
                    subjectsByID[subjectID] = fallback
                }
            }

            // Initial subject sync already caches component kanji. This optional
            // context must never hydrate subjects or delay grading with a request.
            let readingComponentIDs = uniqueInOrder(subjectsByID.values.compactMap {
                AnswerChecker.vocabularyReadingComponentID(for: $0)
            }).sorted()
            if !readingComponentIDs.isEmpty {
                try Task.checkCancellation()
                guard let readLease = effectLifecycle.acquire(.subjectRead) else { return }
                defer { effectLifecycle.release(readLease) }
                let cachedKanji = (try? await subjectRelationsRepository
                    .fetchCachedSubjectDetails(ids: readingComponentIDs)) ?? []
                try Task.checkCancellation()
                guard let contextLease = effectLifecycle.acquire(.subjectRead) else { return }
                defer { effectLifecycle.release(contextLease) }
                vocabularyReadingKanjiByID = cachedKanji.reduce(into: [:]) { result, kanji in
                    if readingComponentIDs.contains(kanji.id), kanji.object == "kanji" {
                        result[kanji.id] = kanji
                    }
                }
            }

            var loadedItems: [QueueItem] = []
            var loadedSessions: [Int: SessionItem] = [:]

            for assignment in assignments {
                let subject: SubjectSnapshot
                if let batchedSubject = subjectsByID[assignment.subjectID] {
                    subject = batchedSubject
                } else if !isReviewingOffline,
                          let fallbackSubject = try await subjectDetailRepository.fetchSubjectDetail(id: assignment.subjectID) {
                    subject = fallbackSubject
                } else {
                    continue
                }

                guard subject.id == assignment.subjectID, subject.object == assignment.subjectType.rawValue else {
                    throw ReviewSessionRestorationError.missingQueueResource(assignment.id)
                }
                let pending = pendingByAssignment[assignment.id]
                let session = SessionItem(
                    assignmentID: assignment.id,
                    subjectID: assignment.subjectID,
                    subjectType: assignment.subjectType.rawValue,
                    incorrectMeaningAnswers: pending?.incorrectMeaningAnswers ?? 0,
                    incorrectReadingAnswers: pending?.incorrectReadingAnswers ?? 0,
                    meaningCorrect: pending?.meaningCompleted ?? false,
                    readingCorrect: pending?.readingCompleted ?? false,
                    hasReadings: subject.hasReadings,
                    pendingUpdatedAt: pending?.updatedAt
                )
                loadedSessions[assignment.id] = session

                if policy == .normal {
                    if !session.meaningCorrect {
                        loadedItems.append(QueueItem(assignment: assignment, subject: subject,
                                                     questionType: .meaning, readyAtStep: Int.min))
                    }
                    if session.hasReadings && !session.readingCorrect {
                        loadedItems.append(QueueItem(assignment: assignment, subject: subject,
                                                     questionType: .reading, readyAtStep: Int.min))
                    }
                }
            }

            sessionItems = loadedSessions

            let assignmentsByID = Dictionary(uniqueKeysWithValues: assignments.map { ($0.id, $0) })

            if let savedSession {
                do {
                    if let assignmentID = savedSession.pendingCommitAssignmentID {
                        if validatedJournals.mutationByAssignment[assignmentID] == nil {
                            try validateLocalFeedbackRecovery(from: savedSession, journals: validatedJournals)
                        } else {
                            _ = try validatedPendingRecoveryPair(
                                from: savedSession,
                                journals: validatedJournals
                            )
                        }
                    }
                    try restoreSession(
                        savedSession,
                        assignmentsByID: assignmentsByID,
                        subjectsByID: subjectsByID,
                        pendingByAssignment: pendingByAssignment,
                        mutationByAssignment: mutationByAssignment
                    )
                    if needsQueueRebuildAfterQuarantine {
                        // Retain compatible prompts. Add fresh intervals through the normal
                        // priority/shuffle policy, without touching the retained sequence.
                        let retainedIDs = Set(sessionItems.keys).union(pendingByAssignment.keys)
                        let closedBatchIDs = (wrapUpAssignmentIDs ?? []).subtracting(retainedIDs)
                        // A limited session must not pull excluded subjects into a recovery rebuild.
                        let newItems = currentQueuePolicy == .normal && sessionSize == nil ? loadedItems.filter {
                            !retainedIDs.contains($0.assignment.id) && !closedBatchIDs.contains($0.assignment.id)
                        } : []
                        let newIDs = Set(newItems.map { $0.assignment.id })
                        unseenQueue += orderedReviewItems(newItems)
                        for (id, item) in loadedSessions where newIDs.contains(id) { sessionItems[id] = item }
                        needsQueueRebuildAfterQuarantine = false
                        if isWrapUpEnabled, wrapUpRemainingCount == 0,
                           pendingCommit == nil, pendingMutation == nil {
                            guard await refreshPendingHalfCompletionCount() else {
                                state = .failed(
                                    "Saved work was archived. Review counts could not be refreshed. Retry to continue."
                                )
                                return
                            }
                            finishWrapUpBoundary()
                            await persistVisibleSession()
                            if let notice = sessionPersistenceNotice {
                                state = .failed(notice)
                                return
                            }
                            loadFailurePreservesDurableSession = false
                            await navigateAfterWrapUp()
                            return
                        }
                        if currentItem == nil, pendingCommit == nil {
                            advanceToNextItem()
                            state = currentItem == nil ? .empty : .ready
                        }
                        await persistVisibleSession()
                    } else if state == .ready, phase == .answering, currentItem == nil,
                              pendingCommit == nil, pendingMutation == nil, !isWrapUpEnabled,
                              userAnswer.isEmpty, attemptHistory.isEmpty, undoCheckpoint == nil {
                        // Finishing a journal without a prompt can commit just
                        // before Next draws the first available question.
                        if !timerModeEnabled { advanceStep() }
                        advanceToNextItem()
                        state = currentItem == nil ? .complete : .ready
                        await persistVisibleSession()
                    } else if savedSession.isWrapUpEnabled, savedSession.wrapUpRemainingCount > 0,
                       savedSession.wrapUpAssignmentIDs == nil {
                        await persistVisibleSession()
                    } else if savedSession.version == ReviewSessionSnapshot.legacyVersion {
                        await persistVisibleSession()
                    }
                    if isWrapUpEnabled, wrapUpRemainingCount == 0,
                       phase == .feedback, !canUndo,
                       pendingCommit == nil, pendingMutation == nil,
                       await refreshPendingHalfCompletionCount() {
                        finishWrapUpBoundary()
                        await persistVisibleSession()
                        await navigateAfterWrapUp()
                    }
                    loadFailurePreservesDurableSession = false
                    return
                } catch {
                    // The mutation journal is separate and remains untouched. An
                    // unsupported or incomplete session is visible instead of being
                    // silently replaced with a freshly shuffled queue.
                    sessionPersistenceNotice = error.localizedDescription
                    state = .failed(error.localizedDescription)
                    return
                }
            }

            let persistedActive = try await reviewSessionRepository.fetchActiveQueueItems()

            if policy == .finishPendingOnly {
                // Fast-forward: serve all active items immediately, no unseen queue.
                unseenQueue = []

                // 1. Load wrong-answer items from the active queue.
                for active in persistedActive where assignmentIDs.contains(active.assignmentID) {
                    guard let subject = subjectsByID[active.subjectID],
                          let assignment = assignmentsByID[active.assignmentID] else { continue }
                    let questionType = QuestionType(rawValue: active.questionType) ?? .meaning
                    let session = loadedSessions[active.assignmentID]
                    let alreadyDone: Bool
                    switch questionType {
                    case .meaning: alreadyDone = session?.meaningCorrect ?? false
                    case .reading: alreadyDone = session?.readingCorrect ?? false
                    }
                    guard !alreadyDone else { continue }
                    // readyAtStep = 0 with stepCount = 0: goes directly into readyPool.
                    insertOrRefreshActive(QueueItem(assignment: assignment, subject: subject,
                                                    questionType: questionType, readyAtStep: 0))
                }

                // 2. Load the uncompleted side of half-completed reviews (one side answered
                //    correctly in a prior session but the other side still pending).
                //    insertOrRefreshActive deduplicates with items already loaded above.
                for (assignmentID, pending) in pendingByAssignment where pending.hasReadings {
                    guard let assignment = assignmentsByID[assignmentID],
                          let subject = subjectsByID[assignment.subjectID] else { continue }
                    if pending.meaningCompleted && !pending.readingCompleted {
                        insertOrRefreshActive(QueueItem(assignment: assignment, subject: subject,
                                                        questionType: .reading, readyAtStep: 0))
                    } else if !pending.meaningCompleted && pending.readingCompleted {
                        insertOrRefreshActive(QueueItem(assignment: assignment, subject: subject,
                                                        questionType: .meaning, readyAtStep: 0))
                    }
                }
            } else {
                unseenQueue = orderedReviewItems(loadedItems)
                // Load persisted active items with TTL reset to reviewTTL from step 0.
                for active in persistedActive where assignmentIDs.contains(active.assignmentID) {
                    guard let subject = subjectsByID[active.subjectID],
                          let assignment = assignmentsByID[active.assignmentID] else { continue }
                    let questionType = QuestionType(rawValue: active.questionType) ?? .meaning
                    let session = loadedSessions[active.assignmentID]
                    let alreadyDone: Bool
                    switch questionType {
                    case .meaning: alreadyDone = session?.meaningCorrect ?? false
                    case .reading: alreadyDone = session?.readingCorrect ?? false
                    }
                    guard !alreadyDone else { continue }
                    // Remove from unseenQueue if present so TTL delay applies.
                    unseenQueue.removeAll {
                        $0.assignment.id == active.assignmentID && $0.questionType == questionType
                    }
                    insertOrRefreshActive(QueueItem(assignment: assignment, subject: subject,
                                                    questionType: questionType,
                                                    readyAtStep: reviewTTL))
                }
            }

            pendingHalfCompletionCount = try await reviewSessionRepository.countHalfCompletions()

            if let (recoveredMutation, recoveredPending) = recoveredMutationPairs.first {
                let id = recoveredPending.assignmentID
                let subject = try recoverySubject(for: recoveredPending, in: subjectsByID)
                if let loaded = sessionItems[id] {
                    guard loaded.subjectID == subject.id, loaded.subjectType == subject.object else {
                        throw ReviewSessionRestorationError.invalidPendingMutation(id)
                    }
                } else {
                    // A submitted review may have left the due queue. Retain its
                    // completed progress without scheduling either side again.
                    guard hasNonPostableCompletion(id, pendingByAssignment, mutationByAssignment) else {
                        throw ReviewSessionRestorationError.missingQueueResource(id)
                    }
                    sessionItems[id] = SessionItem(
                        assignmentID: id,
                        subjectID: subject.id,
                        subjectType: subject.object,
                        incorrectMeaningAnswers: recoveredPending.incorrectMeaningAnswers,
                        incorrectReadingAnswers: recoveredPending.incorrectReadingAnswers,
                        meaningCorrect: recoveredPending.meaningCompleted,
                        readingCorrect: recoveredPending.readingCompleted,
                        hasReadings: recoveredPending.hasReadings,
                        pendingUpdatedAt: recoveredPending.updatedAt
                    )
                }
                pendingCommit = recoveredPending
                pendingMutation = recoveredMutation
                currentSubject = subject
                retryAvailableAt = recoveredMutation.retryAvailableAt
                let message = recoveredMutation.statusMessage ?? "Your completed answers are stored on this device."
                submissionError = message
                if recoveredMutation.phase == .reconciliationRequired {
                    state = .reconciliationRequired(message)
                } else {
                    state = .pendingSubmission(message)
                }
                await persistVisibleSession()
                loadFailurePreservesDurableSession = false
                return
            }

            advanceToNextItem()
            state = currentItem == nil ? .empty : .ready
            // Restored sessions returned above. An expired cold-start cooldown has no study progress.
            if policy == .normal, !isReviewingOffline, pendingByAssignment.isEmpty,
               mutationByAssignment.isEmpty, persistedActive.isEmpty, pendingHalfCompletionCount == 0,
               sessionItems.count > 1, let currentItem {
                let setup = ReviewSessionSetup(prompts: [[currentItem], unseenQueue].joined().lazy.map { item in
                    .init(assignmentID: item.assignment.id, type: item.assignment.subjectType,
                          level: item.subject.level, hasReadings: item.subject.hasReadings)
                })
                freshQueue = FreshQueue(setup: setup, sessions: sessionItems)
            }
            // Today warms new prompts in memory. A visible draft or any prior recovery
            // evidence still follows the normal durable path.
            if !prefetch || hadSavedSession || !pendingByAssignment.isEmpty || !mutationByAssignment.isEmpty
                || !persistedActive.isEmpty || pendingHalfCompletionCount != 0 || isReviewingOffline {
                await persistVisibleSession()
            }
            loadFailurePreservesDurableSession = false
        } catch is CancellationError {
            // Cancellation is lifecycle control, not a user-retryable queue
            // failure. The existing repository snapshot remains authoritative.
            loadFailurePreservesDurableSession = true
            loadUnavailableReason = nil
            retryAvailableAt = nil
            state = .idle
        } catch {
            loadFailurePreservesDurableSession = true
            loadUnavailableReason = (error as? any StudySessionUnavailableError)?.unavailableReason
            recordRetryCooldown(for: error)
            state = .failed(loadUnavailableReason ?? error.localizedDescription)
            if retryAvailableAt != nil {
                if restoreSavedSession {
                    await persistQueueLoadCooldown(preserving: savedSession)
                } else {
                    // Replacement modes intentionally do not restore the old
                    // queue, but a 429 must stamp its deadline onto that durable
                    // queue rather than replace it with an empty failure marker.
                    do {
                        let preservedSession = try await reviewSessionRepository.fetchReviewSession()
                        await persistQueueLoadCooldown(preserving: preservedSession)
                    } catch {
                        sessionPersistenceNotice = "Review retry deadline couldn’t be saved. \(error.localizedDescription)"
                    }
                }
            }
        }
    }

    /// Restores only the local mutation envelope needed for the disabled
    /// recovery card. The richer prompt, queue, and history snapshot remains
    /// durable and is restored by the normal load after the cooldown clears.
    private func restorePendingRecoveryDuringCooldown(
        from savedSession: ReviewSessionSnapshot,
        journals: ValidatedRecoveryJournals,
        permitsFullSessionRestore: Bool
    ) -> Bool {
        let pending: PendingReviewSnapshot
        let mutation: ReviewMutationSnapshot
        do {
            (pending, mutation) = try validatedPendingRecoveryPair(
                from: savedSession,
                journals: journals
            )
        } catch ReviewMutationError.journalMismatch {
            sessionPersistenceNotice = "Saved Review recovery data is incomplete or doesn’t match."
            return false
        } catch {
            sessionPersistenceNotice = error.localizedDescription
            return false
        }

        var restoredFullSession = false
        if permitsFullSessionRestore {
            do {
                let subjectsByID = try savedSession.validatedLocalSubjects()
                try restoreSession(
                    savedSession,
                    assignmentsByID: [:],
                    subjectsByID: subjectsByID,
                    pendingByAssignment: journals.pendingByAssignment,
                    mutationByAssignment: journals.mutationByAssignment
                )
                // The session deadline is authoritative for this local-only launch.
                // Accepted local finalization explicitly bypasses it; POST and
                // reconciliation actions remain gated by their normal guards.
                retryAvailableAt = savedSession.retryAvailableAt
                restoredFullSession = true
            } catch {
                clearRestoredSessionForCooldownFallback()
                sessionPersistenceNotice =
                    "The full saved Review session couldn’t be restored from its local subject bundle. "
                    + error.localizedDescription
            }
        } else {
            clearRestoredSessionForCooldownFallback()
            sessionPersistenceNotice =
                "This older saved Review is preserved read-only until the retry window clears."
        }

        pendingCommit = pending
        pendingMutation = mutation
        requiresSessionReloadBeforePendingAction = !restoredFullSession
        intervalValidationDeadline = savedSession.retryAvailableAt
        let cooldownContext = cooldownContextProvider.context(
            from: savedSession,
            pending: pending,
            mutation: mutation
        )
        prompt = cooldownContext.prompt
        cooldownAnswerContext = cooldownContext.answerContext
        cooldownLastAnswers = cooldownContext.lastAnswers
        let message: String
        switch mutation.phase {
        case .accepted:
            message = "WaniKani accepted this review. Finish saving it on this device."
            state = .pendingSubmission(message)
        case .retryable:
            message = mutation.statusMessage ?? "Your completed review is saved on this device."
            state = .pendingSubmission(message)
        case .reconciliationRequired:
            message = mutation.statusMessage ?? "Review status needs confirmation."
            state = .reconciliationRequired(message)
        case .prepared:
            message = mutation.statusMessage ?? "Your completed review is ready to submit."
            state = .pendingSubmission(message)
        }
        submissionError = message
        loadFailurePreservesDurableSession = true
        return true
    }

    /// Final feedback is durable before Next prepares a transport journal.
    /// Only its exact current-version answer/Undo checkpoint proves that local
    /// pretransport state; every other missing-journal shape remains blocked.
    private func validateLocalFeedbackRecovery(
        from savedSession: ReviewSessionSnapshot,
        journals: ValidatedRecoveryJournals
    ) throws {
        guard let assignmentID = savedSession.pendingCommitAssignmentID,
              let pending = journals.pendingByAssignment[assignmentID] else {
            throw ReviewMutationError.journalMismatch
        }
        try savedSession.validateLocalFeedbackRecovery(
            pending: pending, mutations: Array(journals.mutationByAssignment.values)
        )
    }

    private func validatedPendingRecoveryPair(
        from savedSession: ReviewSessionSnapshot,
        journals: ValidatedRecoveryJournals
    ) throws -> (PendingReviewSnapshot, ReviewMutationSnapshot) {
        guard let assignmentID = savedSession.pendingCommitAssignmentID,
              let pending = journals.pendingByAssignment[assignmentID],
              let mutation = journals.mutationByAssignment[assignmentID],
              pendingMatchesMutation(pending, mutation) else {
            throw ReviewMutationError.journalMismatch
        }
        try savedSession.validatePendingRecoveryIdentity(
            assignmentID: pending.assignmentID,
            subjectID: pending.subjectID,
            subjectType: pending.subjectType
        )
        return (pending, mutation)
    }

    private func clearRestoredSessionForCooldownFallback() {
        currentQueuePolicy = .normal
        phase = .answering
        userAnswer = ""
        lastAnswerCorrect = nil
        answerFeedbackHint = nil
        currentItem = nil
        currentItemSource = nil
        currentSubject = nil
        prompt = nil
        unseenQueue = []
        activeMap = [:]
        wakeBuckets = [:]
        readyPool = []
        sessionItems = [:]
        attemptHistory = []
        undoCheckpoint = nil
        canUndo = false
        isRetryingUndoPersistence = false
        isWrapUpEnabled = false
        wrapUpAssignmentIDs = nil
        wrapUpRemainingCount = 0
        pendingHalfCompletionCount = 0
    }

    private func fetchValidatedRecoveryJournals() async throws -> ValidatedRecoveryJournals {
        let pendingByAssignment = Dictionary(
            uniqueKeysWithValues: try await reviewSessionRepository.fetchPendingReviews()
                .map { ($0.assignmentID, $0) }
        )
        let mutationByAssignment = Dictionary(
            uniqueKeysWithValues: try await reviewSessionRepository.fetchReviewMutations()
                .map { ($0.payload.assignmentID, $0) }
        )
        for mutation in mutationByAssignment.values.sorted(by: recoveryMutationOrder) {
            guard let pending = pendingByAssignment[mutation.payload.assignmentID],
                  pendingMatchesMutation(pending, mutation) else {
                throw ReviewSessionRestorationError.invalidPendingMutation(
                    mutation.payload.assignmentID
                )
            }
        }
        return ValidatedRecoveryJournals(
            pendingByAssignment: pendingByAssignment,
            mutationByAssignment: mutationByAssignment
        )
    }

    private func recoveryMutationOrder(
        _ lhs: ReviewMutationSnapshot,
        _ rhs: ReviewMutationSnapshot
    ) -> Bool {
        lhs.payload.createdAt == rhs.payload.createdAt
            ? lhs.payload.assignmentID < rhs.payload.assignmentID
            : lhs.payload.createdAt < rhs.payload.createdAt
    }

    private func validateCurrentRecoveryAction(
        in journals: ValidatedRecoveryJournals
    ) throws {
        guard let pendingCommit else { return }
        guard journals.pendingByAssignment[pendingCommit.assignmentID] == pendingCommit else {
            throw ReviewSessionRestorationError.invalidPendingMutation(pendingCommit.assignmentID)
        }
        guard let pendingMutation else {
            if journals.mutationByAssignment[pendingCommit.assignmentID] != nil {
                throw ReviewSessionRestorationError.invalidPendingMutation(pendingCommit.assignmentID)
            }
            return
        }
        guard let durableMutation = journals.mutationByAssignment[pendingMutation.payload.assignmentID]
        else {
            throw ReviewSessionRestorationError.invalidPendingMutation(
                pendingMutation.payload.assignmentID
            )
        }
        if durableMutation != pendingMutation {
            let acceptedMarkerWriteInterrupted = pendingMutation.phase == .accepted &&
                durableMutation.phase == .reconciliationRequired &&
                durableMutation.payload == pendingMutation.payload
            guard acceptedMarkerWriteInterrupted else {
                throw ReviewSessionRestorationError.invalidPendingMutation(
                    pendingMutation.payload.assignmentID
                )
            }
        }
    }

    private func pendingMatchesMutation(
        _ pending: PendingReviewSnapshot,
        _ mutation: ReviewMutationSnapshot
    ) -> Bool {
        let payload = mutation.payload
        let pendingMatchesPayload = payload.assignmentID == pending.assignmentID &&
            payload.subjectID == pending.subjectID &&
            payload.subjectType == pending.subjectType &&
            payload.incorrectMeaningAnswers == pending.incorrectMeaningAnswers &&
            payload.incorrectReadingAnswers == pending.incorrectReadingAnswers &&
            payload.createdAt == pending.updatedAt
        guard pendingMatchesPayload else { return false }
        guard mutation.phase == .accepted else { return true }
        return mutation.acceptedResult?.isCoherent(with: payload) == true
    }

    private func orderedReviewItems(_ items: [QueueItem]) -> [QueueItem] {
        let initialItems = shufflesInitialQueue ? items.shuffled(using: &queueRandomGenerator) : items
        return Dictionary(grouping: initialItems) { item in
            reviewPresentationOrder.priority(
                srsStage: item.assignment.srsStage,
                subjectLevel: item.subject.level
            )
        }
        .sorted { $0.key < $1.key }
        .flatMap(\.value)
    }

    // MARK: - Session size

    var reviewSessionSetup: ReviewSessionSetup? {
        guard state == .ready, phase == .answering, !isReviewingOffline, authorizeCompletionDuringOutage == nil,
              !timerModeEnabled, !isWrapUpEnabled, !isLoadingReviewSession, !areAccountEffectsClosed,
              userAnswer.isEmpty, submissionError == nil, answerFeedbackHint == nil, lastAnswerCorrect == nil,
              activeMap.isEmpty, readyPool.isEmpty else { return nil }
        return freshQueue?.setup
    }

    /// Filter whole assignments before applying the budget. Clearing filters
    /// restores excluded prompts without drawing another random number.
    func applySessionSize(_ count: Int, to setup: ReviewSessionSetup) async -> Bool {
        guard !isSubmitting, reviewSessionSetup?.id == setup.id, (1...setup.available).contains(count),
              let lease = effectLifecycle.acquire(.settings) else { return false }
        defer { effectLifecycle.release(lease) }
        // Different choices and paces can select the same subjects. Remember
        // the setup without rewriting an unchanged queue.
        var setup = setup
        if setup.choice == .all, count != setup.matchingCount { setup.choice = .custom }
        if count == (sessionSize?.selected ?? setup.available), setup.filter == freshQueue?.setup.filter {
            freshQueue?.setup = setup
            return true
        }

        isSubmitting = true
        defer { isSubmitting = false }
        await waitForVisibleSessionPersistence()
        guard !Task.isCancelled, reviewSessionSetup?.id == setup.id, let freshQueue, let currentItem else {
            return false
        }

        // Use the live prompts: opening a prefetched session can swap the first
        // question and its companion. A filter can also exclude the visible prompt,
        // so position zero belongs to the same sequence as the unseen prompts.
        var live = [currentItem] + unseenQueue
        if let original = freshQueue.firstBeforeSwap {
            guard ReviewSessionSetup.placeFirst(in: &live, matching: { $0.promptKey == original }) else { return false }
        }
        let source = ReviewSessionSetup.restoring(freshQueue.excluded, into: live)
        var expected = Set<PromptKey>()
        for session in freshQueue.sessions.values {
            expected.insert(PromptKey(assignmentID: session.assignmentID, questionType: .meaning))
            if session.hasReadings {
                expected.insert(PromptKey(assignmentID: session.assignmentID, questionType: .reading))
            }
        }
        for item in source {
            guard expected.remove(item.promptKey) != nil else { return false }
        }
        guard expected.isEmpty else { return false }

        guard let selection = setup.selection(from: source, count: count, assignmentID: \.assignment.id),
              let first = selection.prompts.first else { return false }

        let previous = (unseenQueue, sessionItems, sessionSize)
        func restorePreviousSelection() {
            setCurrentItem(currentItem, source: .unseen)
            (unseenQueue, sessionItems, sessionSize) = previous
        }

        sessionItems = freshQueue.sessions.filter { selection.ids.contains($0.key) }
        if first.assignment.id != currentItem.assignment.id {
            // This pristine queue has no retries. Let the normal picker apply the
            // preferred question side without treating the old prompt as answered.
            unseenQueue = selection.prompts
            pickNormalItem(avoiding: nil)
        }
        var prompts = selection.prompts
        guard let picked = self.currentItem, picked.assignment.id == first.assignment.id,
              ReviewSessionSetup.placeFirst(in: &prompts, matching: { $0.promptKey == picked.promptKey }) else {
            restorePreviousSelection()
            return false
        }
        unseenQueue = Array(prompts.dropFirst())
        sessionSize = count == setup.available ? nil : ReviewSessionSizeSnapshot(selected: count, available: setup.available)
        guard await persistVisibleSession() else {
            if self.freshQueue?.setup.id == setup.id { restorePreviousSelection() }
            return false
        }
        if self.freshQueue?.setup.id == setup.id {
            self.freshQueue?.firstBeforeSwap = picked.promptKey == first.promptKey ? nil : first.promptKey
            self.freshQueue?.excluded = selection.excluded
            self.freshQueue?.setup = setup
        }
        return true
    }

    // MARK: - Submit Answer

    func submitCurrentAnswer() async {
        guard !isStudyMaterialEditorSaving else { return }
        guard let effectLease = effectLifecycle.acquire(.answerPersistence) else { return }
        defer { effectLifecycle.release(effectLease) }
        guard state == .ready,
              phase == .answering,
              let activeItem = currentItem,
              !isSubmitting,
              !userAnswer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }

        do {
            if let authorization = try offlineAuthorizationForCurrentReview(),
               activeItem.subject.level > (try authorization()) {
                throw OfflineReferenceError.accessDenied
            }
        } catch {
            submissionError = "Reconnect to WaniKani to continue reviewing."
            return
        }
        var answer = userAnswer
        isSubmitting = true
        defer { isSubmitting = false }
        await waitForVisibleSessionPersistence()
        if let intervalValidationDeadline {
            guard now() >= intervalValidationDeadline else {
                submissionError = "The saved Review session must be checked after the retry window clears."
                return
            }
            // Keep the draft while a normal load validates the frozen queue.
            // This tap never grades or submits an unvalidated restored prompt.
            guard await persistCurrentAnswerBeforeGrading(answer) else { return }
            await load()
            return
        }
        submissionError = nil
        isRetryingUndoPersistence = false
        guard await persistCurrentAnswerBeforeGrading(answer) else {
            return
        }

        guard var sessionItem = sessionItems[activeItem.assignment.id] else {
            state = .failed("Missing session state")
            return
        }
        let previousSessionItem = sessionItem
        let previousAttemptCount = attemptHistory.count

        let evaluation: AnswerChecker.Evaluation
        switch activeItem.questionType {
        case .meaning:
            let serverEvaluation = AnswerChecker.evaluate(
                answer,
                for: activeItem.subject,
                questionKind: .meaning
            )
            // Exact accepted server meanings need no synonym lookup. The core
            // checker keeps blocked meanings authoritative on either path.
            if serverEvaluation == .correct || serverEvaluation == .whitelistedMeaning {
                evaluation = serverEvaluation
            } else {
                let synonyms: [String]
                do {
                    synonyms = try await fetchMeaningSynonyms(for: activeItem.subject.id)
                } catch {
                    await publishAnswerLookupFailure(error)
                    return
                }
                evaluation = AnswerChecker.evaluate(
                    answer,
                    for: activeItem.subject,
                    questionKind: .meaning,
                    userSynonyms: synonyms
                )
            }
        case .reading:
            let readingEvaluation = AnswerChecker.evaluateReading(
                answer, for: activeItem.subject,
                relatedKanji: activeItem.subject.componentSubjectIDs.compactMap { vocabularyReadingKanjiByID[$0] }
            )
            if readingEvaluation == .incorrect || readingEvaluation == .invalidReadingCharacters {
                let synonyms: [String]
                do {
                    synonyms = try await fetchMeaningSynonyms(for: activeItem.subject.id)
                } catch {
                    await publishAnswerLookupFailure(error)
                    return
                }
                evaluation = AnswerChecker.evaluate(
                    answer,
                    for: activeItem.subject,
                    questionKind: .reading,
                    userSynonyms: synonyms
                )
            } else {
                evaluation = readingEvaluation
            }
        }
        let feedbackHint = Self.feedbackHint(for: evaluation, subject: activeItem.subject)
        if evaluation.requiresNonGradedRetry {
            answerFeedbackHint = feedbackHint
            lastAnswerCorrect = nil
            canUndo = false
            phase = .answering
            await persistVisibleSession()
            return
        }

        // Retry guidance keeps the editable draft. Graded feedback and its
        // durable history must show the same finalized reading as the checker.
        if activeItem.questionType == .reading {
            let primaryType = activeItem.subject.readings.first(where: \.primary)?.type
            let script: RomajiKanaConverter.KanaScript = primaryType == "onyomi" ? .katakana : .hiragana
            answer = RomajiKanaConverter.convert(answer, targetScript: script)
            userAnswer = answer
        }

        let isCorrect = evaluation.isCorrect
        // The study timestamp becomes the frozen submission identity; retry
        // deadlines and local recovery metadata retain the operational clock.
        let gradedAt = studyNow()

        let attemptRecord = ReviewAttemptRecord(
            assignmentID: activeItem.assignment.id,
            subject: activeItem.subject,
            characters: activeItem.subject.characters ?? activeItem.subject.slug,
            subjectMeaning: activeItem.subject.primaryMeaning ?? activeItem.subject.slug,
            questionType: activeItem.questionType,
            userAnswer: answer,
            wasCorrect: isCorrect,
            timestamp: gradedAt,
            startingSRSStage: nil,
            endingSRSStage: nil
        )

        // Capture stepCount before any modification (for undo restore).
        let previousStepCount = stepCount
        let previousPromptSource = currentItemSource

        if isCorrect {
            switch activeItem.questionType {
            case .meaning: sessionItem.meaningCorrect = true
            case .reading: sessionItem.readingCorrect = true
            }
        } else {
            switch activeItem.questionType {
            case .meaning: sessionItem.incorrectMeaningAnswers += 1
            case .reading: sessionItem.incorrectReadingAnswers += 1
            }
        }

        let wasComplete = sessionItem.isComplete
        let pendingReview = PendingReviewSnapshot(
            assignmentID: sessionItem.assignmentID,
            subjectID: sessionItem.subjectID,
            subjectType: sessionItem.subjectType,
            hasReadings: sessionItem.hasReadings,
            meaningCompleted: sessionItem.meaningCorrect,
            readingCompleted: sessionItem.readingCorrect,
            incorrectMeaningAnswers: sessionItem.incorrectMeaningAnswers,
            incorrectReadingAnswers: sessionItem.incorrectReadingAnswers,
            updatedAt: gradedAt,
            originalAvailableAt: activeItem.assignment.availableAt,
            originalSRSStage: activeItem.assignment.srsStage
        )
        sessionItem.pendingUpdatedAt = gradedAt
        // Wrong answer in normal mode: enqueue both sides with TTL.
        var activeMutations: [ActiveMutation] = []
        var removedUnseenItems: [RemovedUnseenItem] = []
        var queuedItems: [QueueItem] = []
        var activeQueueUpserts: [ActiveQueueItemSnapshot] = []
        var activeQueueDeletes: [ActiveQueueItemSnapshot] = []
        let currentKey = PromptKey(
            assignmentID: activeItem.assignment.id,
            questionType: activeItem.questionType
        )
        let servedFromActive = previousPromptSource == .active
        if !isCorrect && !timerModeEnabled {
            // Capture unseen items for this assignment before removing them (for undo).
            removedUnseenItems = unseenQueue.enumerated().compactMap { index, item in
                item.assignment.id == activeItem.assignment.id
                    ? RemovedUnseenItem(index: index, item: item)
                    : nil
            }

            let sides: [QuestionType] = activeItem.subject.hasReadings
                ? [activeItem.questionType, activeItem.questionType.opposite]
                : [activeItem.questionType]

            for side in sides {
                let key = PromptKey(assignmentID: activeItem.assignment.id, questionType: side)
                let previousItem = activeMap[key]
                let hadPersistedEntry = previousItem != nil || (servedFromActive && key == currentKey)
                activeMutations.append(
                    ActiveMutation(
                        key: key,
                        previousItem: previousItem,
                        hadPersistedEntry: hadPersistedEntry
                    )
                )
                let queued = QueueItem(
                    assignment: activeItem.assignment,
                    subject: activeItem.subject,
                    questionType: side,
                    // Next advances once before selecting the following prompt.
                    // Add that transition so TTL counts fully intervening questions.
                    readyAtStep: stepCount + max(0, reviewTTL) + (reviewTTL > 0 ? 1 : 0)
                )
                queuedItems.append(queued)
                activeQueueUpserts.append(
                    ActiveQueueItemSnapshot(
                        assignmentID: activeItem.assignment.id,
                        subjectID: activeItem.assignment.subjectID,
                        subjectType: activeItem.assignment.subjectType.rawValue,
                        questionType: side.rawValue
                    )
                )
            }
        }

        // Delete persistence entry for the served side when it is consumed:
        // - always in fast-forward (correct or wrong), because items are drained
        // - on correct answers in normal mode
        let restoreServedActivePersistence = servedFromActive && (timerModeEnabled || isCorrect)
        if timerModeEnabled || isCorrect {
            activeQueueDeletes.append(
                ActiveQueueItemSnapshot(
                    assignmentID: activeItem.assignment.id,
                    subjectID: activeItem.assignment.subjectID,
                    subjectType: activeItem.assignment.subjectType.rawValue,
                    questionType: activeItem.questionType.rawValue
                )
            )
        }

        let previousAttemptHistory = attemptHistory
        let previousSessionItems = sessionItems
        let previousPendingCommit = pendingCommit
        let previousPendingMutation = pendingMutation
        let previousUnseenQueue = unseenQueue
        let previousActiveMap = activeMap
        let previousWakeBuckets = wakeBuckets
        let previousReadyPool = readyPool
        let previousDelayedOrder = orderedDelayedKeys()
        let previousUndoCheckpoint = undoCheckpoint

        // Project the post-answer private state without publishing feedback. The
        // complete recovery snapshot is committed in the same transaction as
        // pending progress, queue changes, and the mutation preflight.
        attemptHistory.append(attemptRecord)
        sessionItems[activeItem.assignment.id] = sessionItem

        if wasComplete {
            pendingCommit = pendingReview
            pendingMutation = nil
            sessionItems.removeValue(forKey: sessionItem.assignmentID)

            // Paired retries may retain an already-correct companion. Completion
            // consumes it in the same atomic answer write; Undo restores it.
            let companionKey = PromptKey(
                assignmentID: activeItem.assignment.id,
                questionType: activeItem.questionType.opposite
            )
            if let companion = activeMap.removeValue(forKey: companionKey) {
                activeMutations.append(ActiveMutation(
                    key: companionKey, previousItem: companion, hadPersistedEntry: true
                ))
                removeFromWakeBucket(companionKey, readyAtStep: companion.readyAtStep)
                readyPool.removeAll { $0 == companionKey }
                activeQueueDeletes.append(ActiveQueueItemSnapshot(
                    assignmentID: companion.assignment.id,
                    subjectID: companion.assignment.subjectID,
                    subjectType: companion.assignment.subjectType.rawValue,
                    questionType: companion.questionType.rawValue
                ))
            }
        }

        if !queuedItems.isEmpty {
            unseenQueue.removeAll { $0.assignment.id == activeItem.assignment.id }
            for queued in queuedItems {
                insertOrRefreshActive(queued)
            }
        }

        if let existingPrompt = prompt {
            undoCheckpoint = UndoCheckpoint(
                previousPrompt: existingPrompt,
                previousSessionItem: previousSessionItem,
                restoredQueueItem: activeItem,
                previousAttemptCount: previousAttemptCount,
                wasComplete: wasComplete,
                previousStepCount: previousStepCount,
                previousPromptSource: previousPromptSource,
                restoreServedActivePersistence: restoreServedActivePersistence,
                activeMutations: activeMutations,
                removedUnseenItems: removedUnseenItems,
                previousReadyOrder: previousReadyPool,
                previousDelayedOrder: previousDelayedOrder
            )
        } else {
            undoCheckpoint = nil
        }

        let projectedSession = makeSessionSnapshot(
            feedbackProjection: FeedbackProjection(isCorrect: isCorrect, hint: feedbackHint)
        )

        do {
            try await reviewSessionRepository.persistReviewAnswer(
                pendingReview: pendingReview,
                activeQueueUpserts: activeQueueUpserts,
                activeQueueDeletes: activeQueueDeletes,
                sessionSnapshot: projectedSession
            )
        } catch {
            attemptHistory = previousAttemptHistory
            sessionItems = previousSessionItems
            pendingCommit = previousPendingCommit
            pendingMutation = previousPendingMutation
            unseenQueue = previousUnseenQueue
            activeMap = previousActiveMap
            wakeBuckets = previousWakeBuckets
            readyPool = previousReadyPool
            undoCheckpoint = previousUndoCheckpoint
            submissionError = "Answer couldn’t be saved. \(error.localizedDescription) Try again."
            lastAnswerCorrect = nil
            answerFeedbackHint = nil
            canUndo = false
            phase = .answering
            await persistVisibleSession()
            return
        }

        freshQueue = nil
        _ = await refreshPendingHalfCompletionCount()
        lastAnswerCorrect = isCorrect
        answerFeedbackHint = feedbackHint
        phase = .feedback
        canUndo = true
        await persistVisibleSession()
    }

    // MARK: - Next

    /// Sync can replace the cached assignment while the denial stays on screen.
    /// Check the local due queue again before making the original POST eligible.
    private func deniedReviewIsStillDue(
        _ pending: PendingReviewSnapshot, mutation: ReviewMutationSnapshot
    ) async throws -> Bool {
        let due = try await reviewSessionRepository.startReviewSession()
        try Task.checkCancellation()
        guard effectLifecycle.isAcceptingEffects, pendingCommit == pending, pendingMutation == mutation else {
            throw CancellationError()
        }
        let matches = due.filter { $0.id == pending.assignmentID }
        guard matches.count == 1, let current = matches.first else { return false }
        let frozen = currentItem.map(queueSnapshot)
        if let frozen, !matchesReviewInterval(frozen, current) { return false }
        do {
            try validatePendingInterval(pending, currentAssignment: current, frozen: frozen.map { [$0] })
            return true
        } catch ReviewSessionRestorationError.changedAssignmentInterval {
            return false
        }
    }

    func next() async {
        guard !isStudyMaterialEditorSaving else { return }
        let startedOffline = isReviewingOffline
        if requiresSessionReloadBeforePendingAction || pendingActionRequiresIntervalCheck {
            guard retrySecondsRemaining(at: now()) == 0 else { return }
            await load()
            return
        }
        guard let effectLease = effectLifecycle.acquire(.submission) else { return }
        defer { effectLifecycle.release(effectLease) }
        guard !isSubmitting else { return }
        guard !isRetryingUndoPersistence else { return }
        if phase != .feedback {
            guard case .pendingSubmission = state else { return }
        }
        guard submissionError == nil || canPerformPendingSubmissionAction(at: now()) else { return }

        isSubmitting = true
        defer { isSubmitting = false }
        await waitForVisibleSessionPersistence()

        if let commit = pendingCommit {
            do {
                let journals = try await fetchValidatedRecoveryJournals()
                guard isReviewingOffline == startedOffline else { return }
                try validateCurrentRecoveryAction(in: journals)
                if pendingMutation == nil,
                   let authorization = try offlineAuthorizationForCurrentReview() {
                    try await finishOfflineReview(commit, authorization: authorization, startedOffline: startedOffline)
                } else {
                    if isReviewingOffline, pendingMutation?.phase != .accepted { return }
                    let mutation: ReviewMutationSnapshot
                    if let pendingMutation {
                        mutation = pendingMutation
                    } else {
                        mutation = try await reviewSessionRepository.prepareReviewMutation(
                            ReviewMutationPayload(
                                assignmentID: commit.assignmentID,
                                subjectID: commit.subjectID,
                                subjectType: commit.subjectType,
                                incorrectMeaningAnswers: commit.incorrectMeaningAnswers,
                                incorrectReadingAnswers: commit.incorrectReadingAnswers,
                                createdAt: commit.updatedAt
                            )
                        )
                        pendingMutation = mutation
                        await persistVisibleSession()
                    }

                    switch mutation.phase {
                    case .accepted:
                        try await finishAcceptedMutation(mutation)

                    case .prepared, .retryable:
                        if mutation.submissionDeferral == .denied,
                           try await !deniedReviewIsStillDue(commit, mutation: mutation) {
                            await load(policy: currentQueuePolicy)
                            return
                        }
                        let result = try await reviewSessionRepository.submitReviewMutation(mutation)
                        switch result {
                        case .accepted(let accepted):
                            pendingMutation = accepted
                            undoCheckpoint = nil
                            canUndo = false
                            try await finishAcceptedMutation(accepted)

                        case .retryable(let retryable):
                            pendingMutation = retryable
                            undoCheckpoint = nil
                            canUndo = false
                            retryAvailableAt = retryable.retryAvailableAt
                            let message = retryable.statusMessage ?? "The review was not sent. Retry when you’re ready."
                            submissionError = message
                            state = .pendingSubmission(message)
                            await persistVisibleSession()
                            return

                        case .reconciliationRequired(let ambiguous):
                            pendingMutation = ambiguous
                            undoCheckpoint = nil
                            canUndo = false
                            retryAvailableAt = ambiguous.retryAvailableAt
                            let message = ambiguous.statusMessage ?? "The server response was lost. Check status before doing anything else."
                            submissionError = message
                            state = .reconciliationRequired(message)
                            await persistVisibleSession()
                            return
                        }

                    case .reconciliationRequired:
                        let message = mutation.statusMessage ?? "The server response is uncertain. Check status; this review will not be sent again."
                        submissionError = message
                        state = .reconciliationRequired(message)
                        await persistVisibleSession()
                        return
                    }
                }
            } catch is CancellationError {
                // A process/task interruption after an atomic local transaction
                // must not overwrite its safer recovery snapshot with stale UI.
                return
            } catch let error as ReviewSessionRestorationError {
                submissionError = error.localizedDescription
                state = .failed(error.localizedDescription)
                return
            } catch {
                recordRetryCooldown(for: error)
                submissionError = error.localizedDescription
                if pendingMutation?.phase == .accepted {
                    state = .pendingSubmission(
                        "WaniKani accepted this review. Retry local completion; the review will not be sent again."
                    )
                }
                await persistVisibleSession()
                return
            }
            pendingCommit = nil
            pendingMutation = nil
        }
        submissionError = nil
        retryAvailableAt = intervalValidationDeadline

        undoCheckpoint = nil
        canUndo = false
        let recountSucceeded = await refreshPendingHalfCompletionCount()

        // Accepted finalization atomically decrements this boundary. Keeping
        // `enabled + zero` in its recovery snapshot gives a relaunched process
        // an explicit local-only exit marker without retaining a POSTable row.
        if isWrapUpEnabled && wrapUpRemainingCount == 0 {
            // Acceptance already committed the zero boundary. A failed local
            // recount must retain that feedback for Next to retry, not admit
            // another unanswered review beyond the requested limit.
            guard recountSucceeded else {
                await persistVisibleSession()
                return
            }
            finishWrapUpBoundary()
            await persistVisibleSession()
            await navigateAfterWrapUp()
            return
        }

        // Fast-forward: navigate to dashboard when all active items and half-completions are gone.
        if timerModeEnabled {
            let queuesEmpty = recountSucceeded && activeMap.isEmpty && pendingHalfCompletionCount == 0
            if queuesEmpty {
                navigateToTab = .dashboard
                await persistVisibleSession()
                return
            }
        } else {
            // Normal mode: advance one step and drain the corresponding wake bucket.
            advanceStep()
        }

        advanceToNextItem()
        userAnswer = ""
        lastAnswerCorrect = nil
        answerFeedbackHint = nil
        phase = .answering

        state = currentItem == nil ? .complete : .ready
        if currentItem != nil {
            retryAvailableAt = intervalValidationDeadline
        } else {
            intervalValidationDeadline = nil
        }
        await persistVisibleSession()
    }

    private func canPerformPendingSubmissionAction(at date: Date) -> Bool {
        guard !isArchivingStaleWork else { return false }
        if requiresSessionReloadBeforePendingAction {
            return retrySecondsRemaining(at: date) == 0
        }
        return pendingMutation?.phase == .accepted || retrySecondsRemaining(at: date) == 0
    }

    func checkSubmissionStatus() async {
        guard !isReviewingOffline else { return }
        if requiresSessionReloadBeforePendingAction || pendingActionRequiresIntervalCheck {
            guard retrySecondsRemaining(at: now()) == 0 else { return }
            await load()
            return
        }
        guard let effectLease = effectLifecycle.acquire(.reconciliation) else { return }
        defer { effectLifecycle.release(effectLease) }
        guard !isSubmitting, !isArchivingStaleWork,
              retrySecondsRemaining(at: now()) == 0,
              let mutation = pendingMutation,
              mutation.phase == .reconciliationRequired else {
            return
        }

        isSubmitting = true
        defer { isSubmitting = false }
        do {
            let journals = try await fetchValidatedRecoveryJournals()
            try validateCurrentRecoveryAction(in: journals)
            switch try await reviewSessionRepository.reconcileReviewMutation(mutation) {
            case .accepted(let accepted):
                guard accepted.acceptedResult?.isCoherent(with: accepted.payload) == true else {
                    throw ReviewMutationError.journalMismatch
                }
                pendingMutation = accepted
                submissionError = "WaniKani accepted this review. Finish saving it on this device."
                state = .pendingSubmission(submissionError ?? "Review accepted")

            case .notAccepted(let retryable):
                pendingMutation = retryable
                retryAvailableAt = retryable.retryAvailableAt
                submissionError = retryable.statusMessage ?? "WaniKani did not accept this review. You can retry the frozen submission."
                state = .pendingSubmission(submissionError ?? "Review not accepted")

            case .unknown(let unknown):
                pendingMutation = unknown
                retryAvailableAt = unknown.retryAvailableAt
                submissionError = unknown.statusMessage ?? "The server status is still unavailable. No review was sent again."
                state = .reconciliationRequired(submissionError ?? "Review status unavailable")
            }
        } catch is CancellationError {
            return
        } catch let error as ReviewSessionRestorationError {
            submissionError = error.localizedDescription
            state = .failed(error.localizedDescription)
            return
        } catch {
            recordRetryCooldown(for: error)
            submissionError = error.localizedDescription
            state = .reconciliationRequired(error.localizedDescription)
        }
        await persistVisibleSession()
    }

    func continuePastUnconfirmedReview() async {
        guard canContinuePastUnconfirmedReview else { return }
        await setAsideSubmission(.unconfirmed)
    }

    func continuePastDeniedReview() async {
        guard canContinuePastDeniedReview else { return }
        await setAsideSubmission(.denied)
    }

    private func setAsideSubmission(_ deferral: ReviewSubmissionDeferral) async {
        guard let mutation = pendingMutation, mutation.submissionDeferral == deferral,
              let lease = effectLifecycle.acquire(.staleRecovery) else { return }
        isArchivingStaleWork = true
        defer {
            isArchivingStaleWork = false
            effectLifecycle.release(lease)
        }
        await waitForVisibleSessionPersistence()
        do {
            let journals = try await fetchValidatedRecoveryJournals()
            try validateCurrentRecoveryAction(in: journals)
            let session = try await reviewSessionRepository.fetchReviewSession()
            let active = try await reviewSessionRepository.fetchActiveQueueItems()
            let id = mutation.payload.assignmentID
            let request = try makeStaleRecoveryRequest(
                staleIDs: [id], assignments: [], savedSession: session, journals: journals,
                active: active, deferredSubmission: deferral
            )
            try Task.checkCancellation()
            try await reviewSessionRepository.quarantineStaleReviewWork(request)
            await load()
        } catch is CancellationError {
            return
        } catch {
            sessionPersistenceNotice = "Couldn’t set this review aside. \(error.localizedDescription)"
        }
    }

    private func finishAcceptedMutation(_ mutation: ReviewMutationSnapshot) async throws {
        let journals = try await fetchValidatedRecoveryJournals()
        try validateCurrentRecoveryAction(in: journals)
        guard mutation.acceptedResult?.isCoherent(with: mutation.payload) == true else {
            throw ReviewMutationError.journalMismatch
        }
        guard let review = mutation.acceptedResult?.review else {
            throw ReviewMutationError.missingAcceptedResult
        }
        guard let durable = try await reviewSessionRepository.fetchReviewMutation(
            assignmentID: mutation.payload.assignmentID
        ) else {
            throw ReviewMutationError.journalMissing(mutation.payload.assignmentID)
        }
        if durable != mutation {
            guard durable.payload == mutation.payload,
                  durable.phase == .reconciliationRequired else {
                throw ReviewMutationError.journalMismatch
            }
            // The response was authoritative, but its accepted marker was not
            // durable. Retry only local journaling; never call POST again.
            try await reviewSessionRepository.saveReviewMutation(mutation)
        }

        var projectedHistory = attemptHistory
        for index in projectedHistory.indices
        where projectedHistory[index].assignmentID == review.data.assignmentID &&
            !quarantinedAttemptIDs.contains(projectedHistory[index].id) &&
            projectedHistory[index].startingSRSStage == nil && projectedHistory[index].endingSRSStage == nil {
            projectedHistory[index].startingSRSStage = review.data.startingSRSStage
            projectedHistory[index].endingSRSStage = review.data.endingSRSStage
        }
        let projectedWrapUpRemainingCount = isWrapUpEnabled
            ? max(0, wrapUpRemainingCount - 1)
            : wrapUpRemainingCount
        let finalizationSnapshot = makeCompletionSnapshot(
            attemptHistory: projectedHistory,
            wrapUpRemainingCount: projectedWrapUpRemainingCount,
            savedAt: now()
        )
        try await reviewSessionRepository.finalizeAcceptedReviewMutation(
            mutation,
            sessionSnapshot: finalizationSnapshot
        )

        // Publish only after pending progress, accepted resources, mutation
        // cleanup, and the non-Undo recovery snapshot commit together.
        attemptHistory = projectedHistory
        sessionItems.removeValue(forKey: mutation.payload.assignmentID)
        pendingCommit = nil
        pendingMutation = nil
        undoCheckpoint = nil
        canUndo = false
        submissionError = nil
        retryAvailableAt = finalizationSnapshot.retryAvailableAt
        wrapUpRemainingCount = projectedWrapUpRemainingCount
        onConfirmedStudyChange?()
        if waitingOfflineAssignmentIDs.contains(mutation.payload.assignmentID) { startOfflineReviewSync() }
    }

    private func finishOfflineReview(
        _ pending: PendingReviewSnapshot, authorization: OfflineReviewAuthorization, startedOffline: Bool
    ) async throws {
        guard let expected = try await reviewSessionRepository.fetchReviewSession() else {
            throw ReviewMutationError.journalMismatch
        }
        let historyIDs = Set(attemptHistory.filter {
            $0.assignmentID == pending.assignmentID && $0.endingSRSStage == nil
        }.map(\.id))
        let remaining = isWrapUpEnabled ? max(0, wrapUpRemainingCount - 1) : wrapUpRemainingCount
        let successor = makeCompletionSnapshot(
            attemptHistory: attemptHistory, wrapUpRemainingCount: remaining,
            localAttemptIDs: historyIDs, savedAt: now()
        )
        try Task.checkCancellation()
        guard isReviewingOffline == startedOffline else { throw CancellationError() }
        let maximumLevel = try authorization()
        guard let currentSubject, currentSubject.id == pending.subjectID, currentSubject.level <= maximumLevel else {
            throw OfflineReferenceError.accessDenied
        }
        let completion = try await reviewSessionRepository.finalizeOfflineReview(
            pending: pending, expected: expected, successor: successor
        )
        offlineCompletionAttemptIDs.insert(completion.id)
        quarantinedAttemptIDs.formUnion(historyIDs)
        offlineReviewsSaved += 1
        wrapUpRemainingCount = remaining
        waitingOfflineAssignmentIDs.insert(completion.interval.assignmentID)
        if canReachOfflineSync {
            startOfflineReviewSync()
        } else {
            offlineSyncMessage = "Offline reviews are waiting for a connection."
        }
    }

    private func makeCompletionSnapshot(
        attemptHistory projectedHistory: [ReviewAttemptRecord],
        wrapUpRemainingCount projectedWrapUpRemainingCount: Int,
        localAttemptIDs: Set<UUID> = [],
        savedAt: Date
    ) -> ReviewSessionSnapshot {
        let current = makeSessionSnapshot()
        let held = pendingCommit.flatMap { sessionItems[$0.assignmentID] }
        return ReviewSessionSnapshot(
            // Remote acceptance and local cleanup are complete. A prior
            // pending-submission label must not survive this transaction.
            state: "ready",
            stateMessage: nil,
            phase: current.phase,
            queuePolicy: current.queuePolicy,
            sessionSize: current.sessionSize,
            currentItem: current.currentItem,
            currentPromptSource: current.currentPromptSource,
            unseenQueue: current.unseenQueue,
            activeQueue: current.activeQueue,
            readyOrder: current.readyOrder,
            delayedOrder: current.delayedOrder,
            // A journal-only recovery has no feedback prompt or history.
            // Its identity reference expires in this same transaction.
            sessionItems: held.map { item in
                current.sessionItems.filter { $0.assignmentID != item.assignmentID }
            } ?? current.sessionItems,
            stepCount: current.stepCount,
            userAnswer: current.userAnswer,
            lastAnswerCorrect: current.lastAnswerCorrect,
            answerFeedbackHint: current.answerFeedbackHint,
            submissionError: nil,
            retryAvailableAt: intervalValidationDeadline ?? current.retryAvailableAt,
            pendingCommitAssignmentID: nil,
            attemptHistory: projectedHistory.map { record in
                ReviewAttemptSnapshot(
                    id: record.id,
                    assignmentID: record.assignmentID,
                    subjectID: record.subject.id,
                    characters: record.characters,
                    subjectMeaning: record.subjectMeaning,
                    questionType: record.questionType.rawValue,
                    userAnswer: record.userAnswer,
                    wasCorrect: record.wasCorrect,
                    timestamp: record.timestamp,
                    startingSRSStage: record.startingSRSStage,
                    endingSRSStage: record.endingSRSStage
                )
            },
            undo: nil,
            canUndo: false,
            isRetryingUndoPersistence: false,
            isWrapUpEnabled: current.isWrapUpEnabled,
            wrapUpRemainingCount: projectedWrapUpRemainingCount,
            wrapUpAssignmentIDs: current.wrapUpAssignmentIDs,
            timerModeEnabled: current.timerModeEnabled,
            pendingHalfCompletionCount: current.pendingHalfCompletionCount,
            pronunciationRandomOffset: current.pronunciationRandomOffset,
            queueRandomState: current.queueRandomState,
            localResourceBundle: held == nil ? current.localResourceBundle :
                makeLocalResourceBundle(includingPendingSubject: false),
            quarantinedAttemptIDs: localAttemptIDs.isEmpty ? current.quarantinedAttemptIDs :
                quarantinedAttemptIDs.union(localAttemptIDs).sorted { $0.uuidString < $1.uuidString },
            needsQueueRebuildAfterQuarantine: current.needsQueueRebuildAfterQuarantine,
            savedAt: savedAt
        )
    }

    private func recordRetryCooldown(for error: Error) {
        guard case let NetworkError.rateLimited(retryAfter) = error else {
            retryAvailableAt = intervalValidationDeadline
            return
        }
        let retryAt = now().addingTimeInterval(TimeInterval(max(1, retryAfter)))
        retryAvailableAt = max(retryAt, intervalValidationDeadline ?? retryAt)
    }

    private func isQueueLoadFailureSnapshot(
        _ snapshot: ReviewSessionSnapshot
    ) -> Bool {
        snapshot.state == "failed" &&
            snapshot.stateMessage?.hasPrefix("Rate limited.") == true &&
            snapshot.retryAvailableAt != nil &&
            snapshot.currentItem == nil &&
            snapshot.currentPromptSource == nil &&
            snapshot.unseenQueue.isEmpty &&
            snapshot.activeQueue.isEmpty &&
            snapshot.readyOrder.isEmpty &&
            (snapshot.delayedOrder ?? []).isEmpty &&
            snapshot.sessionItems.isEmpty &&
            snapshot.userAnswer.isEmpty &&
            snapshot.attemptHistory.isEmpty &&
            snapshot.undo == nil &&
            snapshot.pendingCommitAssignmentID == nil
    }

    private func persistQueueLoadCooldown(
        preserving savedSession: ReviewSessionSnapshot?
    ) async {
        guard let retryAvailableAt else { return }
        let snapshot = savedSession.map {
            sessionSnapshot($0, replacingRetryAvailableAt: retryAvailableAt)
        } ?? makeSessionSnapshot()
        do {
            try await reviewSessionRepository.saveReviewSession(snapshot)
        } catch {
            sessionPersistenceNotice = "Review retry deadline couldn’t be saved. \(error.localizedDescription)"
        }
    }

    private func sessionSnapshot(
        _ snapshot: ReviewSessionSnapshot,
        replacingRetryAvailableAt retryAvailableAt: Date
    ) -> ReviewSessionSnapshot {
        ReviewSessionSnapshot(
            version: snapshot.version,
            state: snapshot.state,
            stateMessage: snapshot.stateMessage,
            phase: snapshot.phase,
            queuePolicy: snapshot.queuePolicy,
            sessionSize: snapshot.sessionSize,
            currentItem: snapshot.currentItem,
            currentPromptSource: snapshot.currentPromptSource,
            unseenQueue: snapshot.unseenQueue,
            activeQueue: snapshot.activeQueue,
            readyOrder: snapshot.readyOrder,
            delayedOrder: snapshot.delayedOrder,
            sessionItems: snapshot.sessionItems,
            stepCount: snapshot.stepCount,
            userAnswer: snapshot.userAnswer,
            lastAnswerCorrect: snapshot.lastAnswerCorrect,
            answerFeedbackHint: snapshot.answerFeedbackHint,
            submissionError: snapshot.submissionError,
            retryAvailableAt: retryAvailableAt,
            pendingCommitAssignmentID: snapshot.pendingCommitAssignmentID,
            attemptHistory: snapshot.attemptHistory,
            undo: snapshot.undo,
            canUndo: snapshot.canUndo,
            isRetryingUndoPersistence: snapshot.isRetryingUndoPersistence,
            isWrapUpEnabled: snapshot.isWrapUpEnabled,
            wrapUpRemainingCount: snapshot.wrapUpRemainingCount,
            wrapUpAssignmentIDs: snapshot.wrapUpAssignmentIDs,
            timerModeEnabled: snapshot.timerModeEnabled,
            pendingHalfCompletionCount: snapshot.pendingHalfCompletionCount,
            pronunciationRandomOffset: snapshot.pronunciationRandomOffset,
            queueRandomState: snapshot.queueRandomState,
            localResourceBundle: snapshot.localResourceBundle,
            quarantinedAttemptIDs: snapshot.quarantinedAttemptIDs,
            needsQueueRebuildAfterQuarantine: snapshot.needsQueueRebuildAfterQuarantine,
            savedAt: now()
        )
    }

    // MARK: - Undo

    func undo() async {
        guard !isStudyMaterialEditorSaving else { return }
        guard let effectLease = effectLifecycle.acquire(.undo) else { return }
        defer { effectLifecycle.release(effectLease) }
        guard canUndo,
              let checkpoint = undoCheckpoint,
              !isSubmitting,
              pendingMutation == nil || pendingMutation?.phase == .prepared,
              retrySecondsRemaining(at: now()) == 0 else {
            return
        }

        isSubmitting = true
        defer { isSubmitting = false }
        await waitForVisibleSessionPersistence()

        let projection = makeUndoPersistenceProjection(checkpoint, savedAt: now())
        do {
            try await reviewSessionRepository.persistReviewUndo(
                pendingProgress: projection.pendingProgress,
                activeQueueUpserts: projection.activeQueueUpserts,
                activeQueueDeletes: projection.activeQueueDeletes,
                preparedMutationToDelete: projection.preparedMutationToDelete,
                sessionSnapshot: projection.sessionSnapshot
            )
        } catch {
            recordRetryCooldown(for: error)
            submissionError = "Undo couldn’t be saved. \(error.localizedDescription) Try again."
            isRetryingUndoPersistence = true
            await persistVisibleSession()
            return
        }

        publishUndoCheckpoint(
            checkpoint,
            pendingHalfCompletionCount: projection.pendingHalfCompletionCount
        )
    }

    private func publishUndoCheckpoint(
        _ checkpoint: UndoCheckpoint,
        pendingHalfCompletionCount projectedPendingHalfCompletionCount: Int
    ) {
        submissionError = nil
        retryAvailableAt = nil
        isRetryingUndoPersistence = false

        attemptHistory = Array(attemptHistory.prefix(checkpoint.previousAttemptCount))

        // Restore step count.
        stepCount = checkpoint.previousStepCount

        // Revert active-map changes from submit.
        for mutation in checkpoint.activeMutations {
            if let previousItem = mutation.previousItem {
                insertOrRefreshActive(previousItem)
            } else {
                if let item = activeMap.removeValue(forKey: mutation.key) {
                    removeFromWakeBucket(mutation.key, readyAtStep: item.readyAtStep)
                    readyPool.removeAll { $0 == mutation.key }
                }
            }
        }

        // Restore removed unseen prompts at their exact pre-answer positions.
        for removed in checkpoint.removedUnseenItems.sorted(by: { $0.index < $1.index }) {
            let insertionIndex = min(max(0, removed.index), unseenQueue.count)
            unseenQueue.insert(removed.item, at: insertionIndex)
        }

        if let previousReadyOrder = checkpoint.previousReadyOrder {
            restoreSchedulingOrder(
                readyOrder: previousReadyOrder,
                delayedOrder: checkpoint.previousDelayedOrder
            )
        }

        if checkpoint.wasComplete {
            pendingCommit = nil
        }
        if pendingMutation?.phase == .prepared {
            pendingMutation = nil
        }

        sessionItems[checkpoint.previousSessionItem.assignmentID] = checkpoint.previousSessionItem

        currentItem = checkpoint.restoredQueueItem
        currentItemSource = checkpoint.previousPromptSource
        currentSubject = checkpoint.restoredQueueItem.subject
        prompt = checkpoint.previousPrompt
        userAnswer = ""
        lastAnswerCorrect = nil
        answerFeedbackHint = nil
        submissionError = nil
        undoCheckpoint = nil
        canUndo = false
        phase = .answering
        pendingHalfCompletionCount = projectedPendingHalfCompletionCount
    }

    private func makeUndoPersistenceProjection(
        _ checkpoint: UndoCheckpoint,
        savedAt: Date
    ) -> UndoPersistenceProjection {
        let sessionItem = checkpoint.previousSessionItem
        let hasAnyProgress =
            sessionItem.meaningCorrect ||
            sessionItem.readingCorrect ||
            sessionItem.incorrectMeaningAnswers > 0 ||
            sessionItem.incorrectReadingAnswers > 0

        let previousPendingReview: PendingReviewSnapshot?
        if hasAnyProgress {
            previousPendingReview = PendingReviewSnapshot(
                assignmentID: sessionItem.assignmentID,
                subjectID: sessionItem.subjectID,
                subjectType: sessionItem.subjectType,
                hasReadings: sessionItem.hasReadings,
                meaningCompleted: sessionItem.meaningCorrect,
                readingCompleted: sessionItem.readingCorrect,
                incorrectMeaningAnswers: sessionItem.incorrectMeaningAnswers,
                incorrectReadingAnswers: sessionItem.incorrectReadingAnswers,
                updatedAt: sessionItem.pendingUpdatedAt ?? savedAt,
                originalAvailableAt: checkpoint.restoredQueueItem.assignment.availableAt,
                originalSRSStage: checkpoint.restoredQueueItem.assignment.srsStage
            )
        } else {
            previousPendingReview = nil
        }

        var activeQueueUpsertsByID: [String: ActiveQueueItemSnapshot] = [:]
        var activeQueueDeletesByID: [String: ActiveQueueItemSnapshot] = [:]
        func stageUpsert(_ item: ActiveQueueItemSnapshot) {
            let id = "\(item.assignmentID)-\(item.questionType)"
            activeQueueDeletesByID.removeValue(forKey: id)
            activeQueueUpsertsByID[id] = item
        }
        func stageDelete(_ item: ActiveQueueItemSnapshot) {
            let id = "\(item.assignmentID)-\(item.questionType)"
            activeQueueUpsertsByID.removeValue(forKey: id)
            activeQueueDeletesByID[id] = item
        }

        let currentSnapshot = makeSessionSnapshot()
        var projectedActiveByKey = Dictionary(uniqueKeysWithValues: currentSnapshot.activeQueue.map {
            (
                ReviewSessionPromptKeySnapshot(
                    assignmentID: $0.assignmentID,
                    questionType: $0.questionType
                ),
                $0
            )
        })
        var projectedReadyOrder = currentSnapshot.readyOrder
        var projectedDelayedOrder = currentSnapshot.delayedOrder ?? currentSnapshot.activeQueue
            .map(\.key)
            .filter { key in !projectedReadyOrder.contains(key) }

        for mutation in checkpoint.activeMutations {
            let storedKey = ReviewSessionPromptKeySnapshot(
                assignmentID: mutation.key.assignmentID,
                questionType: mutation.key.questionType.rawValue
            )
            projectedReadyOrder.removeAll { $0 == storedKey }
            projectedDelayedOrder.removeAll { $0 == storedKey }
            if let previousItem = mutation.previousItem {
                let storedPreviousItem = queueSnapshot(previousItem)
                projectedActiveByKey[storedKey] = storedPreviousItem
                if storedPreviousItem.readyAtStep <= checkpoint.previousStepCount {
                    projectedReadyOrder.append(storedKey)
                } else {
                    projectedDelayedOrder.append(storedKey)
                }
                stageUpsert(
                    ActiveQueueItemSnapshot(
                        assignmentID: previousItem.assignment.id,
                        subjectID: previousItem.assignment.subjectID,
                        subjectType: previousItem.assignment.subjectType.rawValue,
                        questionType: previousItem.questionType.rawValue
                    )
                )
            } else if mutation.hadPersistedEntry {
                projectedActiveByKey.removeValue(forKey: storedKey)
                stageUpsert(
                    ActiveQueueItemSnapshot(
                        assignmentID: mutation.key.assignmentID,
                        subjectID: sessionItem.subjectID,
                        subjectType: sessionItem.subjectType,
                        questionType: mutation.key.questionType.rawValue
                    )
                )
            } else {
                projectedActiveByKey.removeValue(forKey: storedKey)
                stageDelete(
                    ActiveQueueItemSnapshot(
                        assignmentID: mutation.key.assignmentID,
                        subjectID: sessionItem.subjectID,
                        subjectType: sessionItem.subjectType,
                        questionType: mutation.key.questionType.rawValue
                    )
                )
            }
        }

        if checkpoint.restoreServedActivePersistence {
            stageUpsert(
                ActiveQueueItemSnapshot(
                    assignmentID: sessionItem.assignmentID,
                    subjectID: sessionItem.subjectID,
                    subjectType: sessionItem.subjectType,
                    questionType: checkpoint.previousPrompt.questionType.rawValue
                )
            )
        }

        if let previousReadyOrder = checkpoint.previousReadyOrder {
            projectedReadyOrder = previousReadyOrder.compactMap { key in
                let stored = ReviewSessionPromptKeySnapshot(
                    assignmentID: key.assignmentID,
                    questionType: key.questionType.rawValue
                )
                return projectedActiveByKey[stored] == nil ? nil : stored
            }
        }
        if let previousDelayedOrder = checkpoint.previousDelayedOrder {
            projectedDelayedOrder = previousDelayedOrder.compactMap { key in
                let stored = ReviewSessionPromptKeySnapshot(
                    assignmentID: key.assignmentID,
                    questionType: key.questionType.rawValue
                )
                return projectedActiveByKey[stored] == nil ? nil : stored
            }
        }

        var projectedUnseenQueue = currentSnapshot.unseenQueue
        for removed in checkpoint.removedUnseenItems.sorted(by: { $0.index < $1.index }) {
            let insertionIndex = min(max(0, removed.index), projectedUnseenQueue.count)
            projectedUnseenQueue.insert(queueSnapshot(removed.item), at: insertionIndex)
        }

        var projectedSessionItems = Dictionary(uniqueKeysWithValues: currentSnapshot.sessionItems.map {
            ($0.assignmentID, $0)
        })
        projectedSessionItems[sessionItem.assignmentID] = progressSnapshot(sessionItem)

        let currentPendingIsHalfComplete: Bool
        if checkpoint.wasComplete {
            currentPendingIsHalfComplete = pendingCommit?.isHalfComplete ?? false
        } else if let currentSessionItem = sessionItems[sessionItem.assignmentID] {
            currentPendingIsHalfComplete = PendingReviewSnapshot(
                assignmentID: currentSessionItem.assignmentID,
                subjectID: currentSessionItem.subjectID,
                subjectType: currentSessionItem.subjectType,
                hasReadings: currentSessionItem.hasReadings,
                meaningCompleted: currentSessionItem.meaningCorrect,
                readingCompleted: currentSessionItem.readingCorrect,
                incorrectMeaningAnswers: currentSessionItem.incorrectMeaningAnswers,
                incorrectReadingAnswers: currentSessionItem.incorrectReadingAnswers,
                updatedAt: savedAt
            ).isHalfComplete
        } else {
            currentPendingIsHalfComplete = false
        }
        let projectedHalfCompletionCount = max(
            0,
            pendingHalfCompletionCount - (currentPendingIsHalfComplete ? 1 : 0) +
                ((previousPendingReview?.isHalfComplete == true) ? 1 : 0)
        )

        let projectedAttemptHistory = Array(attemptHistory.prefix(checkpoint.previousAttemptCount))
        let projectedSession = ReviewSessionSnapshot(
            state: "ready",
            phase: ReviewPhase.answering.rawValue,
            queuePolicy: currentQueuePolicy.rawValue,
            sessionSize: sessionSize,
            currentItem: queueSnapshot(checkpoint.restoredQueueItem),
            currentPromptSource: checkpoint.previousPromptSource?.rawValue,
            unseenQueue: projectedUnseenQueue,
            activeQueue: projectedActiveByKey.values.sorted {
                if $0.readyAtStep == $1.readyAtStep {
                    if $0.assignmentID == $1.assignmentID {
                        return $0.questionType < $1.questionType
                    }
                    return $0.assignmentID < $1.assignmentID
                }
                return $0.readyAtStep < $1.readyAtStep
            },
            readyOrder: projectedReadyOrder,
            delayedOrder: projectedDelayedOrder,
            sessionItems: projectedSessionItems.values.sorted { $0.assignmentID < $1.assignmentID },
            stepCount: checkpoint.previousStepCount,
            userAnswer: "",
            lastAnswerCorrect: nil,
            answerFeedbackHint: nil,
            submissionError: nil,
            retryAvailableAt: nil,
            pendingCommitAssignmentID: checkpoint.wasComplete ? nil : pendingCommit?.assignmentID,
            attemptHistory: projectedAttemptHistory.map { record in
                ReviewAttemptSnapshot(
                    id: record.id,
                    assignmentID: record.assignmentID,
                    subjectID: record.subject.id,
                    characters: record.characters,
                    subjectMeaning: record.subjectMeaning,
                    questionType: record.questionType.rawValue,
                    userAnswer: record.userAnswer,
                    wasCorrect: record.wasCorrect,
                    timestamp: record.timestamp,
                    startingSRSStage: record.startingSRSStage,
                    endingSRSStage: record.endingSRSStage
                )
            },
            undo: nil,
            canUndo: false,
            isRetryingUndoPersistence: false,
            isWrapUpEnabled: isWrapUpEnabled,
            wrapUpRemainingCount: wrapUpRemainingCount,
            wrapUpAssignmentIDs: wrapUpAssignmentIDs?.sorted(),
            timerModeEnabled: timerModeEnabled,
            pendingHalfCompletionCount: projectedHalfCompletionCount,
            pronunciationRandomOffset: pronunciationRandomOffset,
            queueRandomState: currentSnapshot.queueRandomState,
            localResourceBundle: currentSnapshot.localResourceBundle,
            quarantinedAttemptIDs: currentSnapshot.quarantinedAttemptIDs,
            needsQueueRebuildAfterQuarantine: currentSnapshot.needsQueueRebuildAfterQuarantine,
            savedAt: savedAt
        )

        return UndoPersistenceProjection(
            pendingProgress: previousPendingReview.map(ReviewPendingProgressMutation.upsert) ??
                .delete(assignmentID: sessionItem.assignmentID),
            activeQueueUpserts: activeQueueUpsertsByID.values.sorted {
                ($0.assignmentID, $0.questionType) < ($1.assignmentID, $1.questionType)
            },
            activeQueueDeletes: activeQueueDeletesByID.values.sorted {
                ($0.assignmentID, $0.questionType) < ($1.assignmentID, $1.questionType)
            },
            preparedMutationToDelete: pendingMutation?.phase == .prepared ? pendingMutation : nil,
            sessionSnapshot: projectedSession,
            pendingHalfCompletionCount: projectedHalfCompletionCount
        )
    }

    // MARK: - Finish-pending mode

    private func navigateAfterWrapUp() async {
        if state == .complete, sessionSize != nil, !isReviewingOffline {
            await returnToToday()
        } else {
            navigateToTab = .dashboard
        }
    }

    /// Consume only the accepted feedback; the next unanswered prompt stays
    /// current so returning to Reviews resumes it without grading or submission.
    private func finishWrapUpBoundary() {
        isWrapUpEnabled = false
        wrapUpAssignmentIDs = nil
        if !timerModeEnabled {
            advanceStep()
        }
        advanceToNextItem()
        userAnswer = ""
        lastAnswerCorrect = nil
        answerFeedbackHint = nil
        phase = .answering
        state = currentItem == nil ? .complete : .ready
    }

    private func startedWrapUpAssignments() -> Set<Int> {
        var started = Set(sessionItems.values.filter {
            $0.pendingUpdatedAt != nil || $0.meaningCorrect || $0.readingCorrect ||
                $0.incorrectMeaningAnswers > 0 || $0.incorrectReadingAnswers > 0
        }.map(\.assignmentID))
        started.formUnion(activeMap.keys.map(\.assignmentID))
        if let pendingCommit { started.insert(pendingCommit.assignmentID) }
        return started
    }

    private static let unfinishedReviewLimit = 10

    /// Keep started work and the current prompt, then fill to ten whole reviews.
    /// Historical overflow drains intact rather than discarding saved answers.
    private func selectedWrapUpAssignments() -> Set<Int> {
        var selected = startedWrapUpAssignments()
        if let currentItem, sessionItems[currentItem.assignment.id] != nil {
            selected.insert(currentItem.assignment.id)
        }
        for item in unseenQueue where selected.count < Self.unfinishedReviewLimit {
            selected.insert(item.assignment.id)
        }
        return selected
    }

    /// Older snapshots stored only the remaining boundary, not its members.
    /// Recover that many subjects without consuming random state or changing queues.
    private func recoveredLegacyWrapUpAssignments(remainingCount: Int) -> Set<Int> {
        let started = startedWrapUpAssignments()
        var candidates: [Int] = []
        if let pendingCommit { candidates.append(pendingCommit.assignmentID) }
        if let currentItem, sessionItems[currentItem.assignment.id] != nil {
            candidates.append(currentItem.assignment.id)
        }
        candidates += (readyPool + orderedDelayedKeys()).map(\.assignmentID).filter { started.contains($0) }
        candidates += unseenQueue.map { $0.assignment.id }.filter { started.contains($0) }
        candidates += started.sorted()
        candidates += unseenQueue.map { $0.assignment.id }
        return Set(uniqueInOrder(candidates).prefix(max(0, remainingCount)))
    }

    /// Consume one navigation request so a later batch can request the same tab.
    func consumeNavigationRequest() -> AppRoute? {
        defer { navigateToTab = nil }
        return navigateToTab
    }

    private func isEligibleForWrapUp(_ assignmentID: Int) -> Bool {
        !isWrapUpEnabled || wrapUpAssignmentIDs?.contains(assignmentID) != false
    }

    /// At capacity, serve only already-started subjects until one is accepted.
    /// Apply this to both new-prompt selection and retry-gap exhaustion checks.
    private func isEligibleForServing(_ assignmentID: Int, started: Set<Int>) -> Bool {
        isEligibleForWrapUp(assignmentID) &&
            (started.count < Self.unfinishedReviewLimit || started.contains(assignmentID))
    }

    /// Mode changes only update durable batch metadata, never the serving queue.
    func setWrapUpEnabled(_ enabled: Bool) async {
        guard let effectLease = effectLifecycle.acquire(.settings) else { return }
        defer { effectLifecycle.release(effectLease) }
        guard state == .ready, !isSubmitting, enabled != isWrapUpEnabled else { return }

        isSubmitting = true
        defer { isSubmitting = false }
        await waitForVisibleSessionPersistence()

        let previousAssignments = wrapUpAssignmentIDs
        let previousEnabled = isWrapUpEnabled
        let previousRemainingCount = wrapUpRemainingCount
        if enabled {
            let selected = selectedWrapUpAssignments()
            guard !selected.isEmpty else { return }
            wrapUpAssignmentIDs = selected
            isWrapUpEnabled = true
            wrapUpRemainingCount = selected.count
        } else {
            isWrapUpEnabled = false
            wrapUpAssignmentIDs = nil
            wrapUpRemainingCount = 0
        }
        do {
            try await reviewSessionRepository.saveReviewSession(makeSessionSnapshot())
            sessionPersistenceNotice = pendingHalfCompletionCountNotice
        } catch {
            wrapUpAssignmentIDs = previousAssignments
            isWrapUpEnabled = previousEnabled
            wrapUpRemainingCount = previousRemainingCount
            sessionPersistenceNotice = "Wrap Up couldn’t be saved. \(error.localizedDescription)"
        }
    }

    func setTimerModeEnabled(_ enabled: Bool) async {
        guard let effectLease = effectLifecycle.acquire(.settings) else { return }
        defer { effectLifecycle.release(effectLease) }
        guard !isSubmitting else { return }

        isSubmitting = true
        defer { isSubmitting = false }
        await waitForVisibleSessionPersistence()
        timerModeEnabled = enabled
        await load(
            policy: enabled ? .finishPendingOnly : .normal,
            restoreSavedSession: false
        )
    }

    // MARK: - Subject details dependencies

    func fetchRelatedSubjects(ids: [Int]) async -> [SubjectSnapshot] {
        guard presentationEffectsAllowed, !Task.isCancelled else { return [] }
        guard let effectLease = effectLifecycle.acquire(.subjectRead) else { return [] }
        defer { effectLifecycle.release(effectLease) }
        guard !ids.isEmpty else { return [] }
        let subjects: [SubjectSnapshot]
        if isReviewingOffline {
            guard let maximumLevel = try? offlineAuthorization?() else { return [] }
            subjects = ((try? await subjectRelationsRepository.fetchCachedSubjectDetails(ids: ids)) ?? [])
                .filter { $0.level <= maximumLevel }
            guard (try? offlineAuthorization?()) == maximumLevel else { return [] }
        } else {
            subjects = (try? await subjectRelationsRepository.fetchSubjectDetails(ids: ids)) ?? []
        }
        guard presentationEffectsAllowed, !Task.isCancelled else { return [] }
        return subjects
    }

    func fetchSubjectDetail(id: Int) async -> SubjectSnapshot? {
        guard presentationEffectsAllowed, !Task.isCancelled else { return nil }
        guard let effectLease = effectLifecycle.acquire(.subjectRead) else { return nil }
        defer { effectLifecycle.release(effectLease) }
        let subject: SubjectSnapshot?
        if isReviewingOffline {
            guard let maximumLevel = try? offlineAuthorization?() else { return nil }
            subject = try? await subjectRelationsRepository.fetchCachedSubjectDetails(ids: [id]).first {
                $0.level <= maximumLevel
            }
            guard (try? offlineAuthorization?()) == maximumLevel else { return nil }
        } else {
            subject = try? await subjectDetailRepository.fetchSubjectDetail(id: id)
        }
        guard presentationEffectsAllowed, !Task.isCancelled else { return nil }
        return subject
    }

    func fetchStudyMaterial(subjectID: Int) async -> StudyMaterialSnapshot? {
        guard presentationEffectsAllowed, !Task.isCancelled else { return nil }
        if isReviewingOffline, await fetchSubjectDetail(id: subjectID) == nil { return nil }
        guard let effectLease = effectLifecycle.acquire(.studyMaterialRead) else { return nil }
        defer { effectLifecycle.release(effectLease) }
        let existing = try? await studyMaterialRepository.fetchStudyMaterial(subjectID: subjectID)
        guard presentationEffectsAllowed, !Task.isCancelled else { return nil }
        if let existing {
            return existing
        }
        guard !isReviewingOffline else { return nil }
        guard presentationEffectsAllowed, !Task.isCancelled else { return nil }
        try? await syncStudyMaterialsAndRecord(subjectIDs: [subjectID])
        guard presentationEffectsAllowed, !Task.isCancelled else { return nil }
        let synchronized = try? await studyMaterialRepository.fetchStudyMaterial(
            subjectID: subjectID
        )
        guard presentationEffectsAllowed, !Task.isCancelled else { return nil }
        return synchronized
    }

    func performStudyMaterialEditorRead(_ operation: @MainActor () async -> Void) async {
        guard remotePresentationEffectsAllowed, let lease = effectLifecycle.acquire(.studyMaterialRead) else { return }
        defer { effectLifecycle.release(lease) }
        await operation()
    }

    func performStudyMaterialEditorSave(_ operation: @MainActor () async -> Bool) async -> Bool {
        guard remotePresentationEffectsAllowed, !isSubmitting, !isStudyMaterialEditorSaving,
              let lease = effectLifecycle.acquire(.studyMaterialWrite) else { return false }
        isStudyMaterialEditorSaving = true
        defer {
            outageSynonyms = nil
            isStudyMaterialEditorSaving = false
            effectLifecycle.release(lease)
        }
        return await operation()
    }

    func saveStudyMaterial(
        subjectID: Int,
        meaningNote: String?,
        readingNote: String?,
        meaningSynonyms: [String]
    ) async -> StudyMaterialSnapshot? {
        guard remotePresentationEffectsAllowed, !Task.isCancelled else { return nil }
        guard let effectLease = effectLifecycle.acquire(.studyMaterialWrite) else { return nil }
        defer { effectLifecycle.release(effectLease) }
        let snapshot = try? await studyMaterialRepository.upsertStudyMaterial(
            subjectID: subjectID,
            meaningNote: meaningNote,
            readingNote: readingNote,
            meaningSynonyms: meaningSynonyms
        )
        guard presentationEffectsAllowed, !Task.isCancelled else { return nil }
        return snapshot
    }

    // MARK: - Complete session persistence

    /// Persists a snapshot requested by the View only when answer submission or
    /// navigation clearing is inactive. Those paths persist their own exact
    /// recovery snapshot and must not be raced by a delayed draft/background
    /// save that was scheduled before the transition started.
    func persistVisibleSessionFromView() async {
        guard !isSubmitting,
              !isArchivingStaleWork,
              !isClearingSessionForNavigation,
              !loadFailurePreservesDurableSession else {
            return
        }
        await persistVisibleSession()
    }

    var canReconnectOfflineReviews: Bool {
        isReviewingOffline && !isLoadingReviewSession && state != .idle && state != .loading &&
            !isSubmitting && !isArchivingStaleWork && !isClearingSessionForNavigation
    }

    func prepareForOfflineReconnect() async -> Bool {
        guard canReconnectOfflineReviews else { return false }
        if loadFailurePreservesDurableSession || hasClearedSessionForNavigation { return true }
        return await persistVisibleSession()
    }

    /// Call only after raising the transition's View-save guard. This drains
    /// every older registered save while preventing a delayed View task from
    /// registering behind the transition-owned atomic write or clear.
    private func waitForVisibleSessionPersistence() async {
        _ = await visibleSessionPersistenceTail?.value
    }

    private func preserveChangedSubmissionDraft(comparedTo answer: String) async -> Bool {
        guard userAnswer != answer else { return false }
        submissionError = "Your answer changed while saving. Check it and submit again."
        // View-triggered draft saves are suppressed during submission. Explicitly
        // retain any queued input update before returning to editable input.
        await persistVisibleSession()
        return true
    }

    private func persistCurrentAnswerBeforeGrading(_ answer: String) async -> Bool {
        if await preserveChangedSubmissionDraft(comparedTo: answer) { return false }
        do {
            try await reviewSessionRepository.saveReviewSession(makeSessionSnapshot())
            if await preserveChangedSubmissionDraft(comparedTo: answer) { return false }
            sessionPersistenceNotice = pendingHalfCompletionCountNotice
            return true
        } catch {
            submissionError = "Answer couldn’t be saved. \(error.localizedDescription) Try again."
            return false
        }
    }

    /// Persists the exact visible/actionable session. Transition methods call
    /// this after durable state changes; the View enters through the guarded
    /// `persistVisibleSessionFromView()` boundary.
    @discardableResult
    func persistVisibleSession() async -> Bool {
        guard let effectLease = effectLifecycle.acquire(.visiblePersistence) else { return false }
        defer { effectLifecycle.release(effectLease) }
        guard state != .idle,
              state != .loading,
              !hasClearedSessionForNavigation else {
            return false
        }

        let operation: VisibleSessionPersistenceOperation = state == .empty
            ? .clear
            : .save(makeSessionSnapshot())
        visibleSessionPersistenceGeneration += 1
        let generation = visibleSessionPersistenceGeneration
        let precedingPersistence = visibleSessionPersistenceTail
        let repository = reviewSessionRepository
        // SwiftUI can launch a persistence task for every draft edit. Preserve
        // invocation order so an older, slower snapshot cannot become durable
        // after a newer one.
        let persistence = Task {
            _ = await precedingPersistence?.value
            do {
                switch operation {
                case .save(let snapshot):
                    try await repository.saveReviewSession(snapshot)
                case .clear:
                    try await repository.clearReviewSession()
                }
                return VisibleSessionPersistenceOutcome.succeeded
            } catch {
                return VisibleSessionPersistenceOutcome.failed(error.localizedDescription)
            }
        }
        visibleSessionPersistenceTail = persistence

        let outcome = await persistence.value
        guard generation == visibleSessionPersistenceGeneration else {
            return false
        }
        visibleSessionPersistenceTail = nil
        switch outcome {
        case .succeeded:
            // Archiving the last selected interval can empty a limited session.
            // Switching tabs bypasses Return to Today, so remember this clear too.
            if case .clear = operation, sessionSize != nil, !isReviewingOffline {
                hasClearedSessionForNavigation = true
            }
            sessionPersistenceNotice = pendingHalfCompletionCountNotice
            return true
        case .failed(let message):
            sessionPersistenceNotice = "Review session couldn’t be saved. \(message)"
            return false
        }
    }

    private func makeSessionSnapshot(
        feedbackProjection: FeedbackProjection? = nil
    ) -> ReviewSessionSnapshot {
        let (stateName, stateMessage): (String, String?) = switch state {
        case .idle: ("idle", nil)
        case .loading: ("loading", nil)
        case .ready: ("ready", nil)
        case .empty: ("empty", nil)
        case .complete: ("complete", nil)
        case .pendingSubmission(let message): ("pendingSubmission", message)
        case .reconciliationRequired(let message): ("reconciliationRequired", message)
        case .failed(let message): ("failed", message)
        }
        let snapshotPhase = feedbackProjection == nil ? phase : .feedback
        let snapshotLastAnswerCorrect: Bool?
        let snapshotAnswerFeedbackHint: String?
        if let feedbackProjection {
            snapshotLastAnswerCorrect = feedbackProjection.isCorrect
            snapshotAnswerFeedbackHint = feedbackProjection.hint
        } else {
            snapshotLastAnswerCorrect = lastAnswerCorrect
            snapshotAnswerFeedbackHint = answerFeedbackHint
        }
        let snapshotCanUndo = feedbackProjection == nil ? canUndo : undoCheckpoint != nil

        return ReviewSessionSnapshot(
            state: stateName,
            stateMessage: stateMessage,
            phase: snapshotPhase.rawValue,
            queuePolicy: currentQueuePolicy.rawValue,
            sessionSize: sessionSize,
            currentItem: currentItem.map(queueSnapshot),
            currentPromptSource: currentItemSource?.rawValue,
            unseenQueue: unseenQueue.map(queueSnapshot),
            activeQueue: activeMap.values.map(queueSnapshot).sorted {
                if $0.readyAtStep == $1.readyAtStep {
                    if $0.assignmentID == $1.assignmentID {
                        return $0.questionType < $1.questionType
                    }
                    return $0.assignmentID < $1.assignmentID
                }
                return $0.readyAtStep < $1.readyAtStep
            },
            readyOrder: readyPool.map {
                ReviewSessionPromptKeySnapshot(
                    assignmentID: $0.assignmentID,
                    questionType: $0.questionType.rawValue
                )
            },
            delayedOrder: orderedDelayedKeys().map {
                ReviewSessionPromptKeySnapshot(
                    assignmentID: $0.assignmentID,
                    questionType: $0.questionType.rawValue
                )
            },
            sessionItems: sessionItems.values.map(progressSnapshot).sorted { $0.assignmentID < $1.assignmentID },
            stepCount: stepCount,
            userAnswer: userAnswer,
            lastAnswerCorrect: snapshotLastAnswerCorrect,
            answerFeedbackHint: snapshotAnswerFeedbackHint,
            submissionError: submissionError,
            retryAvailableAt: retryAvailableAt,
            pendingCommitAssignmentID: pendingCommit?.assignmentID,
            attemptHistory: attemptHistory.map { record in
                ReviewAttemptSnapshot(
                    id: record.id,
                    assignmentID: record.assignmentID,
                    subjectID: record.subject.id,
                    characters: record.characters,
                    subjectMeaning: record.subjectMeaning,
                    questionType: record.questionType.rawValue,
                    userAnswer: record.userAnswer,
                    wasCorrect: record.wasCorrect,
                    timestamp: record.timestamp,
                    startingSRSStage: record.startingSRSStage,
                    endingSRSStage: record.endingSRSStage
                )
            },
            undo: undoCheckpoint.map(undoSnapshot),
            canUndo: snapshotCanUndo,
            isRetryingUndoPersistence: isRetryingUndoPersistence,
            isWrapUpEnabled: isWrapUpEnabled,
            wrapUpRemainingCount: wrapUpRemainingCount,
            wrapUpAssignmentIDs: wrapUpAssignmentIDs?.sorted(),
            timerModeEnabled: timerModeEnabled,
            pendingHalfCompletionCount: pendingHalfCompletionCount,
            pronunciationRandomOffset: pronunciationRandomOffset,
            queueRandomState: queueRandomGenerator.state,
            localResourceBundle: makeLocalResourceBundle(),
            quarantinedAttemptIDs: quarantinedAttemptIDs.isEmpty ? nil : quarantinedAttemptIDs.sorted {
                $0.uuidString < $1.uuidString
            },
            needsQueueRebuildAfterQuarantine: needsQueueRebuildAfterQuarantine ? true : nil,
            savedAt: now()
        )
    }

    /// Captures only subjects already held by this view model. No repository or
    /// transport work is permitted on the session-save path.
    private func makeLocalResourceBundle(includingPendingSubject: Bool = true) -> ReviewSessionLocalResourceBundle {
        var orderedSubjects: [SubjectSnapshot] = []
        var firstSubjectByID: [Int: SubjectSnapshot] = [:]

        func append(_ subject: SubjectSnapshot?) {
            guard let subject else { return }
            if let existing = firstSubjectByID[subject.id] {
                // Keep conflicting values visible as a duplicate so restoration
                // fails closed instead of silently choosing one resource.
                if existing != subject {
                    orderedSubjects.append(subject)
                }
                return
            }
            firstSubjectByID[subject.id] = subject
            orderedSubjects.append(subject)
        }

        append(currentItem?.subject)
        // Reopening a completed answer can leave just the recovery card, with no
        // prompt or history to carry its subject through another interruption.
        if includingPendingSubject, let pending = pendingCommit,
           let progress = sessionItems[pending.assignmentID],
           progress.subjectID == pending.subjectID,
           progress.subjectType == pending.subjectType,
           let subject = currentSubject, subject.id == pending.subjectID,
           subject.object == pending.subjectType {
            append(subject)
        }
        unseenQueue.forEach { append($0.subject) }
        activeMap.values.forEach { append($0.subject) }
        attemptHistory.forEach { append($0.subject) }
        if let undoCheckpoint {
            append(undoCheckpoint.restoredQueueItem.subject)
            undoCheckpoint.activeMutations.forEach { append($0.previousItem?.subject) }
            undoCheckpoint.removedUnseenItems.forEach { append($0.item.subject) }
        }

        return ReviewSessionLocalResourceBundle(
            subjects: orderedSubjects.sorted { $0.id < $1.id }
        )
    }

    private func validateWrapUpRecoveryBoundary(
        _ snapshot: ReviewSessionSnapshot,
        mutationByAssignment: [Int: ReviewMutationSnapshot]
    ) throws {
        if let assignmentIDs = snapshot.wrapUpAssignmentIDs {
            // Restoration may adopt the oldest journal when the visible
            // snapshot predates its pending marker. Validate that effective
            // recovery assignment before any pruning or durable writes.
            let effectivePendingID = snapshot.pendingCommitAssignmentID.flatMap {
                mutationByAssignment[$0]?.payload.assignmentID
            } ?? mutationByAssignment.values.sorted(by: recoveryMutationOrder).first?.payload.assignmentID
                ?? snapshot.pendingCommitAssignmentID
            let selected = Set(assignmentIDs)
            let unfinished = Set(snapshot.sessionItems.map(\.assignmentID))
            let known = unfinished.union(snapshot.attemptHistory.map(\.assignmentID))
                .union(snapshot.pendingCommitAssignmentID.map { [$0] } ?? [])
            var outstanding = unfinished.intersection(selected)
            if let pendingID = effectivePendingID, selected.contains(pendingID) {
                outstanding.insert(pendingID)
            }
            guard snapshot.isWrapUpEnabled, !selected.isEmpty,
                  selected.count == assignmentIDs.count,
                  selected.isSubset(of: known),
                  snapshot.pendingCommitAssignmentID.map({ selected.contains($0) }) ?? true,
                  effectivePendingID.map({ selected.contains($0) }) ?? true,
                  snapshot.wrapUpRemainingCount == outstanding.count,
                  snapshot.currentItem.map({
                      !unfinished.contains($0.assignmentID) || selected.contains($0.assignmentID)
                  }) ?? true else {
                throw ReviewSessionRestorationError.invalidWrapUpBoundary
            }
        }
    }

    private func makeStaleRecoveryRequest(
        staleIDs: Set<Int>, assignments: [AssignmentSnapshot], savedSession: ReviewSessionSnapshot?,
        journals: ValidatedRecoveryJournals, active: [ActiveQueueItemSnapshot],
        deferredSubmission: ReviewSubmissionDeferral? = nil
    ) throws -> ReviewRecoveryQuarantineRequest {
        let pending = Array(journals.pendingByAssignment.values)
        let mutations = Array(journals.mutationByAssignment.values)
        let timestamp = now()
        let assignmentsByID = Dictionary(uniqueKeysWithValues: assignments.map { ($0.id, $0) })
        let reason = switch deferredSubmission {
        case .denied: "WaniKani denied permission to submit this review. Complete it on WaniKani."
        case .unconfirmed: "This review was set aside because WaniKani couldn’t confirm the submission."
        case nil: "The available review no longer matches the saved assignment interval."
        }
        return try ReviewRecoveryQuarantineRequest(
            expectedSession: savedSession, expectedPendingReviews: pending,
            expectedMutations: mutations, expectedActiveQueue: active,
            selections: staleIDs.sorted().map { id in
                ReviewRecoveryQuarantineSelection(
                    assignmentID: id,
                    observedReplacement: assignmentsByID[id].map {
                        ReviewRecoveryIntervalIdentity(
                            assignmentID: $0.id, subjectID: $0.subjectID,
                            subjectType: $0.subjectType.rawValue, availableAt: $0.availableAt, srsStage: $0.srsStage
                        )
                    }
                )
            },
            reason: reason,
            quarantinedAt: timestamp,
            successorSession: savedSession.map {
                ReviewRecoveryQuarantineRequest.successor(
                    from: $0, removing: staleIDs, pendingReviews: pending, savedAt: timestamp
                )
            },
            deferredSubmission: deferredSubmission
        )
    }

    func archiveStaleWorkAndReload() async {
        guard !isArchivingStaleWork, let request = staleRecoveryRequest,
              let lease = effectLifecycle.acquire(.staleRecovery) else { return }
        isArchivingStaleWork = true
        defer {
            isArchivingStaleWork = false
            effectLifecycle.release(lease)
        }
        await waitForVisibleSessionPersistence()
        do {
            try Task.checkCancellation()
            try await reviewSessionRepository.quarantineStaleReviewWork(request)
            staleRecoveryRequest = nil
            await loadArchivedReviewWork()
            await load()
        } catch {
            sessionPersistenceNotice = "Saved work was not archived. \(error.localizedDescription) " +
                "Reload before trying again if the saved work changed."
        }
    }

    func loadArchivedReviewWork() async {
        guard let lease = effectLifecycle.acquire(.staleRecovery) else { return }
        defer { effectLifecycle.release(lease) }
        do {
            let archives = try await reviewSessionRepository.fetchReviewQuarantines()
            let offline = try await reviewSessionRepository.fetchOfflineReviewCompletions()
            try Task.checkCancellation()
            if let maximumLevel = try offlineAuthorization?() {
                let subjectIDs = Set(offline.map { $0.interval.subjectID })
                let subjects = try await subjectRelationsRepository.fetchCachedSubjectDetails(ids: Array(subjectIDs))
                guard try offlineAuthorization?() == maximumLevel else { throw OfflineReferenceError.accessDenied }
                let visible = Set(subjects.filter { $0.level <= maximumLevel }.map(\.id))
                savedOfflineReviewWork = offline.filter { visible.contains($0.interval.subjectID) }
                archivedReviewWork = []
            } else {
                savedOfflineReviewWork = offline
                archivedReviewWork = archives
            }
            archiveReadError = nil
        } catch {
            if isReviewingOffline {
                savedOfflineReviewWork = []
                archivedReviewWork = []
            }
            archiveReadError = "Saved review archives could not be read. \(error.localizedDescription)"
        }
    }

    func checkUnconfirmedOfflineReview(id: UUID) async -> String {
        guard offlineStudyAvailability == .enabled, !isReviewingOffline,
              let lease = effectLifecycle.acquire(.offlineSync) else {
            return "Reconnect to WaniKani to check this review."
        }
        defer { effectLifecycle.release(lease) }
        do {
            let canReviewAgain = try await reviewSessionRepository.allowFreshReview(afterUnconfirmedOfflineReview: id)
            await loadArchivedReviewWork()
            guard canReviewAgain else {
                return "WaniKani could not confirm that the original review is still due. Your answer is still saved."
            }
            offersNewSessionForReleasedReviews = true
            if state == .empty || state == .complete {
                await startNewSessionForReleasedReviews()
                return "The card was returned to Reviews. Your original answer is still saved."
            }
            return "Start a new session when you finish your current reviews. Your original answer is still saved."
        } catch {
            return "Couldn’t check this review. Your answer is still saved. Try again when you’re connected."
        }
    }

    func startNewSessionForReleasedReviews() async {
        guard !isReviewingOffline, offersNewSessionForReleasedReviews, state == .empty || state == .complete else {
            return
        }
        await load(restoreSavedSession: false)
        if state == .ready || state == .empty { offersNewSessionForReleasedReviews = false }
    }

    /// Assignment IDs outlive individual review intervals. Recovery may only
    /// reuse answers when the original interval still matches the refreshed cache.
    private func recoveryIntervalMismatches(
        assignments: [AssignmentSnapshot],
        savedSession: ReviewSessionSnapshot?,
        pendingByAssignment: [Int: PendingReviewSnapshot],
        mutationByAssignment: [Int: ReviewMutationSnapshot]
    ) -> Set<Int> {
        let assignmentsByID = Dictionary(uniqueKeysWithValues: assignments.map { ($0.id, $0) })
        var staleIDs: Set<Int> = []
        var frozenEntries: [ReviewSessionQueueEntrySnapshot] = []
        if let savedSession {
            frozenEntries = savedSession.unseenQueue + savedSession.activeQueue
            if let current = savedSession.currentItem,
               !isFinalizedFeedbackHistory(
                   current,
                   in: savedSession,
                   pendingByAssignment: pendingByAssignment,
                   mutationByAssignment: mutationByAssignment
               ) {
                frozenEntries.append(current)
            }
            if let undo = savedSession.undo {
                frozenEntries += [undo.previousPrompt, undo.restoredQueueItem]
                frozenEntries += undo.removedUnseenItems
                frozenEntries += undo.removedUnseenPositions?.map(\.item) ?? []
                frozenEntries += undo.activeMutations.compactMap(\.previousItem)
            }
        }
        for stored in frozenEntries {
            // Movement cannot prove that a particular uncertain POST was accepted.
            // Keep its original prompt solely for the non-POSTable recovery card.
            if hasNonPostableCompletion(stored.assignmentID, pendingByAssignment, mutationByAssignment) { continue }
            guard let current = assignmentsByID[stored.assignmentID],
                  matchesReviewInterval(stored, current) else {
                staleIDs.insert(stored.assignmentID)
                continue
            }
        }

        let frozenByAssignment = Dictionary(grouping: frozenEntries, by: \.assignmentID)
        for pending in pendingByAssignment.values {
            if hasNonPostableCompletion(pending.assignmentID, pendingByAssignment, mutationByAssignment) { continue }
            do {
                try validatePendingInterval(
                    pending,
                    currentAssignment: assignmentsByID[pending.assignmentID],
                    frozen: frozenByAssignment[pending.assignmentID]
                )
            } catch {
                staleIDs.insert(pending.assignmentID)
            }
        }
        return staleIDs
    }

    private func hasNonPostableCompletion(
        _ assignmentID: Int,
        _ pending: [Int: PendingReviewSnapshot],
        _ mutations: [Int: ReviewMutationSnapshot]
    ) -> Bool {
        guard pending[assignmentID]?.isComplete == true,
              let mutation = mutations[assignmentID] else { return false }
        return mutation.phase == .reconciliationRequired || mutation.phase == .accepted
    }

    private func matchesReviewInterval(
        _ stored: ReviewSessionQueueEntrySnapshot,
        _ current: AssignmentSnapshot
    ) -> Bool {
        stored.assignmentID == current.id && stored.subjectID == current.subjectID &&
            stored.subjectType == current.subjectType.rawValue &&
            stored.availableAt == current.availableAt && stored.srsStage == current.srsStage
    }

    private func validatePendingInterval(
        _ pending: PendingReviewSnapshot,
        currentAssignment: AssignmentSnapshot?,
        frozen: [ReviewSessionQueueEntrySnapshot]?
    ) throws {
        guard let current = currentAssignment,
              pending.subjectID == current.subjectID,
              pending.subjectType == current.subjectType.rawValue else {
            throw ReviewSessionRestorationError.changedAssignmentInterval(pending.assignmentID)
        }
        if let originalStage = pending.originalSRSStage {
            guard originalStage == current.srsStage,
                  pending.originalAvailableAt == current.availableAt else {
                throw ReviewSessionRestorationError.changedAssignmentInterval(pending.assignmentID)
            }
        } else if pending.originalAvailableAt != nil {
            // A partial explicit identity is damaged data, not a legacy row.
            throw ReviewSessionRestorationError.changedAssignmentInterval(pending.assignmentID)
        } else if let frozen = frozen, !frozen.isEmpty {
            guard frozen.allSatisfy({ matchesReviewInterval($0, current) }) else {
                throw ReviewSessionRestorationError.changedAssignmentInterval(pending.assignmentID)
            }
        } else {
            // Legacy rows have no interval fields. The current interval must
            // already have existed when the saved answer was graded.
            guard let availableAt = current.availableAt, availableAt <= pending.updatedAt else {
                throw ReviewSessionRestorationError.changedAssignmentInterval(pending.assignmentID)
            }
        }
    }

    /// Atomic accepted finalization removes the journal but retains the last
    /// prompt as non-actionable feedback. Its original interval is history,
    /// even if the same assignment is now due for another review.
    private func isFinalizedFeedbackHistory(
        _ current: ReviewSessionQueueEntrySnapshot,
        in snapshot: ReviewSessionSnapshot,
        pendingByAssignment: [Int: PendingReviewSnapshot],
        mutationByAssignment: [Int: ReviewMutationSnapshot]
    ) -> Bool {
        guard snapshot.state == "ready", snapshot.phase == "feedback",
              snapshot.pendingCommitAssignmentID == nil,
              !snapshot.canUndo, snapshot.undo == nil,
              snapshot.lastAnswerCorrect == true,
              pendingByAssignment[current.assignmentID] == nil,
              mutationByAssignment[current.assignmentID] == nil,
              !snapshot.sessionItems.contains(where: { $0.assignmentID == current.assignmentID }) ||
                hasReplacementQueued(for: current, in: snapshot),
              !snapshot.isRetryingUndoPersistence, snapshot.submissionError == nil,
              let attempt = snapshot.attemptHistory.last,
              attempt.assignmentID == current.assignmentID, attempt.subjectID == current.subjectID,
              attempt.questionType == current.questionType, attempt.wasCorrect,
              attempt.userAnswer == snapshot.userAnswer,
              (attempt.startingSRSStage == current.srsStage && attempt.endingSRSStage != nil) ||
                offlineCompletionAttemptIDs.contains(attempt.id) else {
            return false
        }
        return true
    }

    private func hasReplacementQueued(
        for history: ReviewSessionQueueEntrySnapshot, in snapshot: ReviewSessionSnapshot
    ) -> Bool {
        let replacements = (snapshot.unseenQueue + snapshot.activeQueue).filter {
            $0.assignmentID == history.assignmentID
        }
        return !replacements.isEmpty && replacements.allSatisfy {
            $0.availableAt != history.availableAt || $0.srsStage != history.srsStage
        }
    }

    // Both a journal by itself and a restored session need a matching
    // subject. Never save an unrelated fallback over a usable local copy.
    private func recoverySubject(
        for pending: PendingReviewSnapshot, in subjectsByID: [Int: SubjectSnapshot]
    ) throws -> SubjectSnapshot {
        guard let subject = subjectsByID[pending.subjectID],
              subject.id == pending.subjectID,
              subject.object == pending.subjectType,
              subject.hasReadings == pending.hasReadings else {
            throw ReviewSessionRestorationError.missingQueueResource(pending.assignmentID)
        }
        return subject
    }

    private func restoreSession(
        _ snapshot: ReviewSessionSnapshot,
        assignmentsByID: [Int: AssignmentSnapshot],
        subjectsByID: [Int: SubjectSnapshot],
        pendingByAssignment: [Int: PendingReviewSnapshot],
        mutationByAssignment: [Int: ReviewMutationSnapshot]
    ) throws {
        guard ReviewSessionSnapshot.isKnownVersion(snapshot.version) else {
            throw ReviewMutationError.unsupportedVersion(snapshot.version)
        }
        try validateWrapUpRecoveryBoundary(snapshot, mutationByAssignment: mutationByAssignment)

        func queueItem(_ stored: ReviewSessionQueueEntrySnapshot) throws -> QueueItem {
            // Keep the original interval with its frozen answers and Undo state.
            // Refreshed assignment identity was checked before restoration.
            let assignment = AssignmentSnapshot(
                id: stored.assignmentID,
                subjectID: stored.subjectID,
                subjectType: SubjectType(rawValue: stored.subjectType) ?? .radical,
                srsStage: stored.srsStage,
                availableAt: stored.availableAt,
                unlockedAt: stored.unlockedAt,
                startedAt: stored.startedAt,
                passedAt: stored.passedAt,
                burnedAt: stored.burnedAt,
                hidden: stored.hidden
            )
            guard let subject = subjectsByID[stored.subjectID],
                  subject.id == stored.subjectID, subject.object == stored.subjectType,
                  let questionType = QuestionType(rawValue: stored.questionType) else {
                throw ReviewSessionRestorationError.missingQueueResource(stored.assignmentID)
            }
            return QueueItem(
                assignment: assignment,
                subject: subject,
                questionType: questionType,
                readyAtStep: stored.readyAtStep
            )
        }

        currentQueuePolicy = QueuePolicy(rawValue: snapshot.queuePolicy) ?? .normal
        sessionSize = snapshot.sessionSize
        quarantinedAttemptIDs = Set(snapshot.quarantinedAttemptIDs ?? [])
        needsQueueRebuildAfterQuarantine = snapshot.needsQueueRebuildAfterQuarantine == true
        timerModeEnabled = snapshot.timerModeEnabled
        stepCount = snapshot.stepCount
        // Legacy sessions keep their visible prompt and queue order. A stable
        // fallback makes the upgrade independent of the new process's seed.
        queueRandomGenerator.state = snapshot.queueRandomState ??
            (UInt64(truncatingIfNeeded: snapshot.pronunciationRandomOffset) ^
             UInt64(truncatingIfNeeded: snapshot.stepCount) ^ 0x9E3779B97F4A7C15)
        unseenQueue = try snapshot.unseenQueue.map(queueItem)
        activeMap = [:]
        wakeBuckets = [:]
        readyPool = []
        var storedActiveOrder: [PromptKey] = []
        for stored in snapshot.activeQueue {
            let item = try queueItem(stored)
            let key = PromptKey(assignmentID: item.assignment.id, questionType: item.questionType)
            activeMap[key] = item
            storedActiveOrder.append(key)
        }
        for storedKey in snapshot.readyOrder {
            guard let questionType = QuestionType(rawValue: storedKey.questionType) else { continue }
            let key = PromptKey(assignmentID: storedKey.assignmentID, questionType: questionType)
            guard activeMap[key] != nil else { continue }
            readyPool.append(key)
        }
        let readySet = Set(readyPool)
        var scheduledKeys = readySet
        let storedDelayedOrder: [PromptKey]
        if let delayedOrder = snapshot.delayedOrder {
            storedDelayedOrder = try delayedOrder.map { storedKey in
                guard let questionType = QuestionType(rawValue: storedKey.questionType) else {
                    throw ReviewSessionRestorationError.invalidQuestionType(storedKey.questionType)
                }
                return PromptKey(
                    assignmentID: storedKey.assignmentID,
                    questionType: questionType
                )
            }
        } else {
            // Version-1 snapshots did not persist delayed insertion order. Their
            // activeQueue array is already stable-sorted, so use it as a
            // deterministic compatibility order instead of Dictionary/Set order.
            storedDelayedOrder = storedActiveOrder
        }
        for key in storedDelayedOrder where !scheduledKeys.contains(key) {
            guard let item = activeMap[key] else { continue }
            appendToWakeBucket(key, readyAtStep: item.readyAtStep)
            scheduledKeys.insert(key)
        }
        for key in stableDelayedFallbackKeys(excluding: scheduledKeys) {
            guard let item = activeMap[key] else { continue }
            appendToWakeBucket(key, readyAtStep: item.readyAtStep)
            scheduledKeys.insert(key)
        }

        sessionItems = Dictionary(uniqueKeysWithValues: snapshot.sessionItems.map { stored in
            (
                stored.assignmentID,
                SessionItem(
                    assignmentID: stored.assignmentID,
                    subjectID: stored.subjectID,
                    subjectType: stored.subjectType,
                    incorrectMeaningAnswers: stored.incorrectMeaningAnswers,
                    incorrectReadingAnswers: stored.incorrectReadingAnswers,
                    meaningCorrect: stored.meaningCorrect,
                    readingCorrect: stored.readingCorrect,
                    hasReadings: stored.hasReadings,
                    pendingUpdatedAt: stored.pendingUpdatedAt ??
                        pendingByAssignment[stored.assignmentID]?.updatedAt
                )
            )
        })

        if let storedCurrent = snapshot.currentItem {
            let restoredCurrent = try queueItem(storedCurrent)
            let restoredSource = snapshot.currentPromptSource.flatMap(PromptSource.init(rawValue:)) ?? .unseen
            setCurrentItem(restoredCurrent, source: restoredSource)
        } else {
            currentItem = nil
            currentItemSource = nil
            currentSubject = nil
            prompt = nil
        }

        attemptHistory = try snapshot.attemptHistory.map { stored in
            guard let subject = subjectsByID[stored.subjectID],
                  let questionType = QuestionType(rawValue: stored.questionType) else {
                throw ReviewSessionRestorationError.missingHistoryResource(stored.subjectID)
            }
            return ReviewAttemptRecord(
                id: stored.id,
                assignmentID: stored.assignmentID,
                subject: subject,
                characters: stored.characters,
                subjectMeaning: stored.subjectMeaning,
                questionType: questionType,
                userAnswer: stored.userAnswer,
                wasCorrect: stored.wasCorrect,
                timestamp: stored.timestamp,
                startingSRSStage: stored.startingSRSStage,
                endingSRSStage: stored.endingSRSStage
            )
        }

        phase = ReviewPhase(rawValue: snapshot.phase) ?? .answering
        userAnswer = snapshot.userAnswer
        lastAnswerCorrect = snapshot.lastAnswerCorrect
        answerFeedbackHint = snapshot.answerFeedbackHint
        submissionError = snapshot.submissionError
        retryAvailableAt = snapshot.retryAvailableAt
        pendingCommit = snapshot.pendingCommitAssignmentID.flatMap { pendingByAssignment[$0] }
        pendingMutation = snapshot.pendingCommitAssignmentID.flatMap { mutationByAssignment[$0] }
        isRetryingUndoPersistence = snapshot.isRetryingUndoPersistence
        isWrapUpEnabled = snapshot.isWrapUpEnabled
        wrapUpRemainingCount = snapshot.wrapUpRemainingCount
        wrapUpAssignmentIDs = snapshot.wrapUpAssignmentIDs.map(Set.init)
        pendingHalfCompletionCount = snapshot.pendingHalfCompletionCount
        pronunciationRandomOffset = snapshot.pronunciationRandomOffset

        undoCheckpoint = try snapshot.undo.map { stored in
            let restored = try queueItem(stored.restoredQueueItem)
            let removedUnseenItems: [RemovedUnseenItem]
            if let indexedItems = stored.removedUnseenPositions {
                removedUnseenItems = try indexedItems.map { indexed in
                    RemovedUnseenItem(index: indexed.index, item: try queueItem(indexed.item))
                }
            } else {
                // Historical snapshots had no indices and intentionally retain
                // their append-on-Undo behavior rather than guessing positions.
                removedUnseenItems = try stored.removedUnseenItems.enumerated().map { offset, item in
                    RemovedUnseenItem(index: snapshot.unseenQueue.count + offset, item: try queueItem(item))
                }
            }
            let previousReadyOrder: [PromptKey]?
            if let storedReadyOrder = stored.previousReadyOrder {
                previousReadyOrder = try storedReadyOrder.map { storedKey in
                    guard let questionType = QuestionType(rawValue: storedKey.questionType) else {
                        throw ReviewSessionRestorationError.invalidQuestionType(storedKey.questionType)
                    }
                    return PromptKey(
                        assignmentID: storedKey.assignmentID,
                        questionType: questionType
                    )
                }
            } else {
                previousReadyOrder = nil
            }
            let previousDelayedOrder: [PromptKey]?
            if let storedDelayedOrder = stored.previousDelayedOrder {
                previousDelayedOrder = try storedDelayedOrder.map { storedKey in
                    guard let questionType = QuestionType(rawValue: storedKey.questionType) else {
                        throw ReviewSessionRestorationError.invalidQuestionType(storedKey.questionType)
                    }
                    return PromptKey(
                        assignmentID: storedKey.assignmentID,
                        questionType: questionType
                    )
                }
            } else {
                previousDelayedOrder = nil
            }
            return UndoCheckpoint(
                previousPrompt: Prompt(
                    subjectCharacters: restored.subject.characters ?? restored.subject.slug,
                    subjectMeaning: restored.subject.primaryMeaning ?? restored.subject.slug,
                    questionType: restored.questionType,
                    subjectType: restored.subject.object
                ),
                previousSessionItem: SessionItem(
                    assignmentID: stored.previousSessionItem.assignmentID,
                    subjectID: stored.previousSessionItem.subjectID,
                    subjectType: stored.previousSessionItem.subjectType,
                    incorrectMeaningAnswers: stored.previousSessionItem.incorrectMeaningAnswers,
                    incorrectReadingAnswers: stored.previousSessionItem.incorrectReadingAnswers,
                    meaningCorrect: stored.previousSessionItem.meaningCorrect,
                    readingCorrect: stored.previousSessionItem.readingCorrect,
                    hasReadings: stored.previousSessionItem.hasReadings,
                    pendingUpdatedAt: stored.previousSessionItem.pendingUpdatedAt ??
                        pendingByAssignment[stored.previousSessionItem.assignmentID]?.updatedAt
                ),
                restoredQueueItem: restored,
                previousAttemptCount: stored.previousAttemptCount,
                wasComplete: stored.wasComplete,
                previousStepCount: stored.previousStepCount,
                previousPromptSource: stored.previousPromptSource.flatMap(PromptSource.init(rawValue:)),
                restoreServedActivePersistence: stored.restoreServedActivePersistence,
                activeMutations: try stored.activeMutations.map { mutation in
                    guard let questionType = QuestionType(rawValue: mutation.key.questionType) else {
                        throw ReviewSessionRestorationError.invalidQuestionType(mutation.key.questionType)
                    }
                    return ActiveMutation(
                        key: PromptKey(
                            assignmentID: mutation.key.assignmentID,
                            questionType: questionType
                        ),
                        previousItem: try mutation.previousItem.map(queueItem),
                        hadPersistedEntry: mutation.hadPersistedEntry
                    )
                },
                removedUnseenItems: removedUnseenItems,
                previousReadyOrder: previousReadyOrder,
                previousDelayedOrder: previousDelayedOrder
            )
        }
        canUndo = snapshot.canUndo && undoCheckpoint != nil

        state = switch snapshot.state {
        case "ready": .ready
        case "empty": .empty
        case "complete": .complete
        case "pendingSubmission": .pendingSubmission(snapshot.stateMessage ?? "Review ready to save")
        case "reconciliationRequired": .reconciliationRequired(snapshot.stateMessage ?? "Review status needs confirmation")
        case "failed": .failed(snapshot.stateMessage ?? "Review session could not be restored")
        default: currentItem == nil ? .empty : .ready
        }

        // The separate mutation journal is authoritative. A process can stop
        // after a durable mutation transition but before the visible session is
        // updated, so restoration must never downgrade that phase or hide it
        // behind an older feedback snapshot.
        if pendingMutation == nil {
            let recoveredPair = mutationByAssignment.values
                .sorted(by: recoveryMutationOrder)
                .compactMap { mutation -> (ReviewMutationSnapshot, PendingReviewSnapshot)? in
                    guard let pending = pendingByAssignment[mutation.payload.assignmentID] else {
                        return nil
                    }
                    return (mutation, pending)
                }
                .first
            if let recoveredPair {
                pendingMutation = recoveredPair.0
                pendingCommit = recoveredPair.1
            }
        }
        if let pendingMutation, let pendingCommit {
            guard pendingMatchesMutation(pendingCommit, pendingMutation) else {
                throw ReviewSessionRestorationError.invalidPendingMutation(
                    pendingCommit.assignmentID
                )
            }
            currentSubject = try recoverySubject(for: pendingCommit, in: subjectsByID)
            retryAvailableAt = pendingMutation.retryAvailableAt
            switch pendingMutation.phase {
            case .accepted:
                undoCheckpoint = nil
                canUndo = false
                let message = "WaniKani accepted this review. Finish saving it on this device."
                submissionError = message
                state = .pendingSubmission(message)
            case .reconciliationRequired:
                undoCheckpoint = nil
                canUndo = false
                let message = pendingMutation.statusMessage ?? "Review status needs confirmation."
                submissionError = message
                state = .reconciliationRequired(message)
            case .retryable:
                undoCheckpoint = nil
                canUndo = false
                let message = pendingMutation.statusMessage ?? "Your completed review is saved on this device."
                submissionError = message
                state = .pendingSubmission(message)
            case .prepared:
                break
            }
        }
        if isWrapUpEnabled, wrapUpRemainingCount > 0, wrapUpAssignmentIDs == nil {
            let selected = recoveredLegacyWrapUpAssignments(remainingCount: wrapUpRemainingCount)
            guard !selected.isEmpty else { throw ReviewSessionRestorationError.invalidWrapUpBoundary }
            wrapUpAssignmentIDs = selected
            wrapUpRemainingCount = selected.count
        }
    }

    private func queueSnapshot(_ item: QueueItem) -> ReviewSessionQueueEntrySnapshot {
        ReviewSessionQueueEntrySnapshot(
            assignmentID: item.assignment.id,
            subjectID: item.subject.id,
            subjectType: item.assignment.subjectType.rawValue,
            questionType: item.questionType.rawValue,
            readyAtStep: item.readyAtStep,
            srsStage: item.assignment.srsStage,
            availableAt: item.assignment.availableAt,
            unlockedAt: item.assignment.unlockedAt,
            startedAt: item.assignment.startedAt,
            passedAt: item.assignment.passedAt,
            burnedAt: item.assignment.burnedAt,
            hidden: item.assignment.hidden
        )
    }

    private func progressSnapshot(_ item: SessionItem) -> ReviewSessionProgressSnapshot {
        ReviewSessionProgressSnapshot(
            assignmentID: item.assignmentID,
            subjectID: item.subjectID,
            subjectType: item.subjectType,
            incorrectMeaningAnswers: item.incorrectMeaningAnswers,
            incorrectReadingAnswers: item.incorrectReadingAnswers,
            meaningCorrect: item.meaningCorrect,
            readingCorrect: item.readingCorrect,
            hasReadings: item.hasReadings,
            pendingUpdatedAt: item.pendingUpdatedAt
        )
    }

    private func undoSnapshot(_ checkpoint: UndoCheckpoint) -> ReviewSessionUndoSnapshot {
        let restored = queueSnapshot(checkpoint.restoredQueueItem)
        return ReviewSessionUndoSnapshot(
            previousPrompt: restored,
            previousSessionItem: progressSnapshot(checkpoint.previousSessionItem),
            restoredQueueItem: restored,
            previousAttemptCount: checkpoint.previousAttemptCount,
            wasComplete: checkpoint.wasComplete,
            previousStepCount: checkpoint.previousStepCount,
            previousPromptSource: checkpoint.previousPromptSource?.rawValue,
            restoreServedActivePersistence: checkpoint.restoreServedActivePersistence,
            activeMutations: checkpoint.activeMutations.map { mutation in
                ReviewSessionActiveMutationSnapshot(
                    key: ReviewSessionPromptKeySnapshot(
                        assignmentID: mutation.key.assignmentID,
                        questionType: mutation.key.questionType.rawValue
                    ),
                    previousItem: mutation.previousItem.map(queueSnapshot),
                    hadPersistedEntry: mutation.hadPersistedEntry
                )
            },
            removedUnseenItems: checkpoint.removedUnseenItems.map { queueSnapshot($0.item) },
            removedUnseenPositions: checkpoint.removedUnseenItems.map {
                ReviewSessionIndexedQueueEntrySnapshot(
                    index: $0.index,
                    item: queueSnapshot($0.item)
                )
            },
            previousReadyOrder: checkpoint.previousReadyOrder?.map {
                ReviewSessionPromptKeySnapshot(
                    assignmentID: $0.assignmentID,
                    questionType: $0.questionType.rawValue
                )
            },
            previousDelayedOrder: checkpoint.previousDelayedOrder?.map {
                ReviewSessionPromptKeySnapshot(
                    assignmentID: $0.assignmentID,
                    questionType: $0.questionType.rawValue
                )
            }
        )
    }

    // MARK: - Private helpers

    private struct ValidatedRecoveryJournals {
        let pendingByAssignment: [Int: PendingReviewSnapshot]
        let mutationByAssignment: [Int: ReviewMutationSnapshot]
    }

    private enum ReviewSessionRestorationError: LocalizedError {
        case missingQueueResource(Int)
        case missingHistoryResource(Int)
        case invalidQuestionType(String)
        case invalidPendingMutation(Int)
        case invalidWrapUpBoundary
        case changedAssignmentInterval(Int)

        var errorDescription: String? {
            switch self {
            case .missingQueueResource(let assignmentID):
                "Review assignment \(assignmentID) is unavailable; the saved queue was preserved."
            case .missingHistoryResource(let subjectID):
                "Review subject \(subjectID) is unavailable; Last Answers was preserved."
            case .invalidQuestionType(let value):
                "The saved Review question type “\(value)” is unsupported."
            case .invalidWrapUpBoundary:
                "The saved Wrap Up batch could not be validated. Your review progress was preserved."
            case .changedAssignmentInterval(let assignmentID):
                "The review interval for assignment \(assignmentID) changed or could not be verified. " +
                    "Saved answers and submission records were preserved; they will not be applied to another interval."
            case .invalidPendingMutation(let assignmentID):
                "Review recovery for assignment \(assignmentID) could not be validated. No new review was sent; the existing journal was preserved."
            }
        }
    }

    private static func feedbackHint(for evaluation: AnswerChecker.Evaluation, subject: SubjectSnapshot) -> String? {
        switch evaluation {
        case .correct, .whitelistedMeaning, .userSynonym, .incorrect:
            return nil
        case .meaningWithTypo:
            return meaningTypoHint
        case .blacklistedMeaning:
            return blacklistedMeaningHint
        case .smallKanaMismatch:
            return smallKanaMismatchHint
        case .invalidReadingCharacters:
            return invalidReadingCharactersHint
        case .alternateKanjiReading:
            if subject.object == "vocabulary" { return kanjiReadingForVocabularyHint }
            let acceptedTypes = Set(subject.readings.filter(\.acceptedAnswer).compactMap(\.type))
            let requestedType = acceptedTypes == ["onyomi"] ? "on'yomi"
                : acceptedTypes == ["kunyomi"] ? "kun'yomi"
                : acceptedTypes == ["nanori"] ? "nanori" : "accepted"
            return "\(alternateKanjiReadingHint) Try the \(requestedType) reading."
        case .verbPrefixMissing:
            return verbPrefixMissingHint
        case .meaningEnteredForReading:
            return meaningEnteredForReadingHint
        case .readingEnteredForMeaning:
            return readingEnteredForMeaningHint
        }
    }

    nonisolated private static let meaningTypoHint =
        "Your spelling was a bit off. Check the meaning to make sure you are correct."
    nonisolated private static let blacklistedMeaningHint =
        "That meaning is not accepted. Try another meaning."
    nonisolated private static let smallKanaMismatchHint =
        "Check the small and full-size kana in this reading, then try again."
    nonisolated private static let invalidReadingCharactersHint =
        "Use kana for the reading. Remove any remaining letters, numbers, or punctuation and try again."
    // Existing graded feedback may still carry the previous hint on restoration.
    nonisolated private static let legacySmallKanaMismatchHint =
        "Use the small kana (ゃ, ゅ, or ょ) in this reading."
    nonisolated private static let alternateKanjiReadingHint =
        "That is another reading of this kanji."
    nonisolated private static let kanjiReadingForVocabularyHint =
        "That is a kanji reading. This question asks for the vocabulary reading. Try again."
    nonisolated private static let verbPrefixMissingHint =
        "This is a verb. Begin the meaning with “to.”"
    private static let answerLookupErrorPrefix =
        "Answer couldn’t be checked because saved synonyms are unavailable."
    private static let meaningEnteredForReadingHint =
        "WaniKani is looking for the reading, not the meaning. Try the reading again."
    private static let readingEnteredForMeaningHint =
        "WaniKani is looking for the meaning, not the reading. Try the meaning again."

    private static func answerLookupFailureMessage(for error: Error) -> String {
        "\(answerLookupErrorPrefix) \(error.localizedDescription) Try again."
    }

    private func offlineAuthorizationForCurrentReview() throws -> OfflineReviewAuthorization? {
        try offlineAuthorization ?? authorizeCompletionDuringOutage?()
    }

    private func fetchMeaningSynonyms(for subjectID: Int) async throws -> [String] {
        if let authorization = try offlineAuthorizationForCurrentReview() {
            let known: [Int: [String]]
            if isReviewingOffline {
                known = offlineSynonyms
            } else if let outageSynonyms {
                known = outageSynonyms
            } else {
                known = try await studyMaterialRepository.fetchOfflineReviewSynonyms()
                if authorizeCompletionDuringOutage != nil { outageSynonyms = known }
            }
            guard let subject = currentSubject, subject.id == subjectID, subject.level <= (try authorization()),
                  let synonyms = known[subjectID] else {
                throw OfflineReferenceError.unavailable
            }
            return synonyms
        }
        if !syncedStudyMaterialSubjectIDs.contains(subjectID) {
            try await syncStudyMaterialsAndRecord(subjectIDs: [subjectID])
        }

        return try await studyMaterialRepository
            .fetchStudyMaterial(subjectID: subjectID)?
            .meaningSynonyms ?? []
    }

    private func syncStudyMaterialsAndRecord(subjectIDs: [Int]) async throws {
        try await studyMaterialRepository.syncStudyMaterials(subjectIDs: subjectIDs)
        syncedStudyMaterialSubjectIDs.formUnion(subjectIDs)
    }

    private func publishAnswerLookupFailure(_ error: Error) async {
        submissionError = Self.answerLookupFailureMessage(for: error)
        lastAnswerCorrect = nil
        answerFeedbackHint = nil
        canUndo = false
        phase = .answering
        await persistVisibleSession()
    }

    private func refreshPendingHalfCompletionCount() async -> Bool {
        do {
            pendingHalfCompletionCount = try await reviewSessionRepository.countHalfCompletions()
            pendingHalfCompletionCountNotice = nil
            return true
        } catch {
            let notice = "Saved Review progress could not be recounted. \(error.localizedDescription)"
            pendingHalfCompletionCountNotice = notice
            sessionPersistenceNotice = notice
            return false
        }
    }

    private func fetchSubjectsByID(for assignments: [AssignmentSnapshot]) async throws -> [Int: SubjectSnapshot] {
        let subjectIDs = uniqueInOrder(assignments.map(\.subjectID))
        guard !subjectIDs.isEmpty else { return [:] }
        let subjects = try await subjectRelationsRepository.fetchSubjectDetails(ids: subjectIDs)
        return Dictionary(uniqueKeysWithValues: subjects.map { ($0.id, $0) })
    }

    private func uniqueInOrder(_ ids: [Int]) -> [Int] {
        var seen: Set<Int> = []
        var ordered: [Int] = []
        ordered.reserveCapacity(ids.count)

        for id in ids where seen.insert(id).inserted {
            ordered.append(id)
        }
        return ordered
    }

    /// Flatten delayed buckets by wake step while retaining insertion order
    /// among peers that become eligible together.
    private func orderedDelayedKeys() -> [PromptKey] {
        wakeBuckets.keys.sorted().flatMap { wakeBuckets[$0] ?? [] }
    }

    private func appendToWakeBucket(_ key: PromptKey, readyAtStep: Int) {
        var bucket = wakeBuckets[readyAtStep] ?? []
        bucket.removeAll { $0 == key }
        bucket.append(key)
        wakeBuckets[readyAtStep] = bucket
    }

    private func removeFromWakeBucket(_ key: PromptKey, readyAtStep: Int) {
        guard var bucket = wakeBuckets[readyAtStep] else { return }
        bucket.removeAll { $0 == key }
        if bucket.isEmpty {
            wakeBuckets.removeValue(forKey: readyAtStep)
        } else {
            wakeBuckets[readyAtStep] = bucket
        }
    }

    /// Metadata can be absent in historical snapshots or omit a newly-added
    /// active key. Sorting supplies deterministic compatibility behavior without
    /// claiming the exact pre-upgrade insertion order is recoverable.
    private func stableDelayedFallbackKeys(excluding scheduledKeys: Set<PromptKey>) -> [PromptKey] {
        activeMap
            .filter { !scheduledKeys.contains($0.key) }
            .sorted { lhs, rhs in
                if lhs.value.readyAtStep != rhs.value.readyAtStep {
                    return lhs.value.readyAtStep < rhs.value.readyAtStep
                }
                if lhs.key.assignmentID != rhs.key.assignmentID {
                    return lhs.key.assignmentID < rhs.key.assignmentID
                }
                return lhs.key.questionType.rawValue < rhs.key.questionType.rawValue
            }
            .map(\.key)
    }

    private func restoreSchedulingOrder(
        readyOrder: [PromptKey],
        delayedOrder: [PromptKey]?
    ) {
        readyPool = readyOrder.filter { activeMap[$0] != nil }
        wakeBuckets = [:]
        var scheduledKeys = Set(readyPool)

        for key in delayedOrder ?? [] where !scheduledKeys.contains(key) {
            guard let item = activeMap[key] else { continue }
            appendToWakeBucket(key, readyAtStep: item.readyAtStep)
            scheduledKeys.insert(key)
        }
        for key in stableDelayedFallbackKeys(excluding: scheduledKeys) {
            guard let item = activeMap[key] else { continue }
            appendToWakeBucket(key, readyAtStep: item.readyAtStep)
            scheduledKeys.insert(key)
        }
    }

    /// Insert or refresh an item in the active map with O(1) dedup and TTL-refresh.
    private func insertOrRefreshActive(_ item: QueueItem) {
        let key = PromptKey(assignmentID: item.assignment.id, questionType: item.questionType)

        // Remove from old placement if already present.
        if let existing = activeMap[key] {
            removeFromWakeBucket(key, readyAtStep: existing.readyAtStep)
            readyPool.removeAll { $0 == key }
        }

        activeMap[key] = item

        if item.readyAtStep <= stepCount {
            readyPool.append(key)
        } else {
            appendToWakeBucket(key, readyAtStep: item.readyAtStep)
        }
    }

    /// Increment stepCount and drain the corresponding wake bucket into readyPool.
    private func advanceStep() {
        stepCount += 1
        if let waking = wakeBuckets.removeValue(forKey: stepCount) {
            readyPool.append(contentsOf: waking)
        }
    }

    /// Choose fairly between eligible new/retry pools, then randomize retries.
    /// Prefer a different subject across both pools before flipping the coin.
    private func pickNormalItem(avoiding previousSubjectID: Int?) {
        let started = startedWrapUpAssignments()
        let eligibleUnseenIndex = unseenQueue.firstIndex {
            isEligibleForServing($0.assignment.id, started: started)
        }
        let eligibleReadyKeys = readyPool.filter { isEligibleForWrapUp($0.assignmentID) }
        let differentUnseenIndex = unseenQueue.firstIndex {
            isEligibleForServing($0.assignment.id, started: started) && $0.subject.id != previousSubjectID
        }
        let differentReadyKeys = eligibleReadyKeys.filter { key in
            guard let item = activeMap[key] else { return false }
            return item.subject.id != previousSubjectID
        }
        let hasDifferentSubject = differentUnseenIndex != nil || !differentReadyKeys.isEmpty
        let unseenIndex = differentUnseenIndex ?? (hasDifferentSubject ? nil : eligibleUnseenIndex)
        let readyKeys = hasDifferentSubject ? differentReadyKeys : eligibleReadyKeys

        if !readyKeys.isEmpty &&
            (unseenIndex == nil || queueRandomGenerator.index(upperBound: 2) == 0) {
            let key = readyKeys[queueRandomGenerator.index(upperBound: readyKeys.count)]
            guard let index = readyPool.firstIndex(of: key),
                  let item = activeMap.removeValue(forKey: key) else { return }
            readyPool.remove(at: index)
            setCurrentItem(item, source: .active)
        } else if let unseenIndex {
            setCurrentItem(unseenQueue.remove(at: unseenIndex), source: .unseen)
        }
    }

    private func advanceToNextItem() {
        let previousSubjectID = currentItem?.subject.id
        currentItem = nil
        currentItemSource = nil
        prompt = nil
        currentSubject = nil

        if timerModeEnabled {
            // Fast-forward: pick any item from activeMap (TTL is irrelevant).
            guard !activeMap.isEmpty else { return }
            let key = activeMap.keys.sorted {
                if $0.assignmentID == $1.assignmentID {
                    return $0.questionType.rawValue < $1.questionType.rawValue
                }
                return $0.assignmentID < $1.assignmentID
            }[0]
            guard let item = activeMap.removeValue(forKey: key) else { return }
            removeFromWakeBucket(key, readyAtStep: item.readyAtStep)
            readyPool.removeAll { $0 == key }
            setCurrentItem(item, source: .active)
            return
        }

        // Normal mode: Next has already advanced the completed-question clock.
        let started = startedWrapUpAssignments()
        if !unseenQueue.contains(where: { isEligibleForServing($0.assignment.id, started: started) }) &&
            !readyPool.contains(where: { isEligibleForWrapUp($0.assignmentID) }) {
            // A short queue can exhaust its unseen items before an incorrect answer's
            // retry TTL expires. With no filler work available, advance directly to the
            // next wake step instead of incorrectly declaring the session complete.
            guard let nextWakeStep = activeMap.values.filter({ isEligibleForWrapUp($0.assignment.id) })
                .map(\.readyAtStep).min() else { return }
            stepCount = max(stepCount, nextWakeStep)

            let dueWakeSteps = wakeBuckets.keys.filter { $0 <= stepCount }.sorted()
            for wakeStep in dueWakeSteps {
                if let waking = wakeBuckets.removeValue(forKey: wakeStep) {
                    readyPool.append(contentsOf: waking)
                }
            }
        }
        pickNormalItem(avoiding: previousSubjectID)
    }

    private func setCurrentItem(_ item: QueueItem, source: PromptSource) {
        currentItem = item
        currentItemSource = source
        currentSubject = item.subject
        prompt = Prompt(
            subjectCharacters: item.subject.characters ?? item.subject.slug,
            subjectMeaning: item.subject.primaryMeaning ?? item.subject.slug,
            questionType: item.questionType,
            subjectType: item.subject.object
        )
    }
}
