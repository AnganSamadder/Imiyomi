import Foundation

// MARK: - Sendable Snapshots for Cross-Actor Communication

/// Sendable snapshot of persisted in-progress review state.
public struct PendingReviewSnapshot: Sendable, Hashable, Identifiable {
    public let assignmentID: Int
    public let subjectID: Int
    public let subjectType: String
    public let hasReadings: Bool
    public let meaningCompleted: Bool
    public let readingCompleted: Bool
    public let incorrectMeaningAnswers: Int
    public let incorrectReadingAnswers: Int
    public let updatedAt: Date
    /// Optional for legacy rows. Together these freeze the interval being answered.
    public let originalAvailableAt: Date?
    public let originalSRSStage: Int?

    public var id: Int { assignmentID }

    public init(
        assignmentID: Int,
        subjectID: Int,
        subjectType: String,
        hasReadings: Bool,
        meaningCompleted: Bool,
        readingCompleted: Bool,
        incorrectMeaningAnswers: Int,
        incorrectReadingAnswers: Int,
        updatedAt: Date,
        originalAvailableAt: Date? = nil,
        originalSRSStage: Int? = nil
    ) {
        self.assignmentID = assignmentID
        self.subjectID = subjectID
        self.subjectType = subjectType
        self.hasReadings = hasReadings
        self.meaningCompleted = meaningCompleted
        self.readingCompleted = readingCompleted
        self.incorrectMeaningAnswers = incorrectMeaningAnswers
        self.incorrectReadingAnswers = incorrectReadingAnswers
        self.updatedAt = updatedAt
        self.originalAvailableAt = originalAvailableAt
        self.originalSRSStage = originalSRSStage
    }

    public var isHalfComplete: Bool {
        hasReadings && (meaningCompleted != readingCompleted)
    }

    /// Whether every answer required for this review has been graded locally.
    public var isComplete: Bool {
        meaningCompleted && (!hasReadings || readingCompleted)
    }
}

/// Sendable snapshot of an active queue item (a delayed re-queue entry).
public struct ActiveQueueItemSnapshot: Sendable, Hashable {
    public let assignmentID: Int
    public let subjectID: Int
    public let subjectType: String
    public let questionType: String   // "Meaning" | "Reading"

    public init(assignmentID: Int, subjectID: Int, subjectType: String, questionType: String) {
        self.assignmentID = assignmentID
        self.subjectID = subjectID
        self.subjectType = subjectType
        self.questionType = questionType
    }
}

// MARK: - Complete Review-session recovery

/// Stable key for a persisted Review prompt.
public struct ReviewSessionPromptKeySnapshot: Sendable, Codable, Hashable {
    public let assignmentID: Int
    public let questionType: String

    public init(assignmentID: Int, questionType: String) {
        self.assignmentID = assignmentID
        self.questionType = questionType
    }
}

/// One exact queue position in a persisted Review session.
public struct ReviewSessionQueueEntrySnapshot: Sendable, Codable, Hashable {
    public let assignmentID: Int
    public let subjectID: Int
    public let subjectType: String
    public let questionType: String
    public let readyAtStep: Int
    public let srsStage: Int
    public let availableAt: Date?
    public let unlockedAt: Date?
    public let startedAt: Date?
    public let passedAt: Date?
    public let burnedAt: Date?
    public let hidden: Bool

    public init(
        assignmentID: Int,
        subjectID: Int,
        subjectType: String,
        questionType: String,
        readyAtStep: Int,
        srsStage: Int,
        availableAt: Date?,
        unlockedAt: Date?,
        startedAt: Date?,
        passedAt: Date?,
        burnedAt: Date?,
        hidden: Bool
    ) {
        self.assignmentID = assignmentID
        self.subjectID = subjectID
        self.subjectType = subjectType
        self.questionType = questionType
        self.readyAtStep = readyAtStep
        self.srsStage = srsStage
        self.availableAt = availableAt
        self.unlockedAt = unlockedAt
        self.startedAt = startedAt
        self.passedAt = passedAt
        self.burnedAt = burnedAt
        self.hidden = hidden
    }

    public var key: ReviewSessionPromptKeySnapshot {
        ReviewSessionPromptKeySnapshot(assignmentID: assignmentID, questionType: questionType)
    }
}

/// One removed unseen prompt and its exact pre-answer queue position.
public struct ReviewSessionIndexedQueueEntrySnapshot: Sendable, Codable, Hashable {
    public let index: Int
    public let item: ReviewSessionQueueEntrySnapshot

    public init(index: Int, item: ReviewSessionQueueEntrySnapshot) {
        self.index = index
        self.item = item
    }
}

/// Completed halves and incorrect counts for one assignment in the active session.
public struct ReviewSessionProgressSnapshot: Sendable, Codable, Hashable {
    public let assignmentID: Int
    public let subjectID: Int
    public let subjectType: String
    public let incorrectMeaningAnswers: Int
    public let incorrectReadingAnswers: Int
    public let meaningCorrect: Bool
    public let readingCorrect: Bool
    public let hasReadings: Bool
    /// Timestamp of the durable pending row represented by this progress.
    /// Optional so version-1 session snapshots continue to decode.
    public let pendingUpdatedAt: Date?

    public init(
        assignmentID: Int,
        subjectID: Int,
        subjectType: String,
        incorrectMeaningAnswers: Int,
        incorrectReadingAnswers: Int,
        meaningCorrect: Bool,
        readingCorrect: Bool,
        hasReadings: Bool,
        pendingUpdatedAt: Date? = nil
    ) {
        self.assignmentID = assignmentID
        self.subjectID = subjectID
        self.subjectType = subjectType
        self.incorrectMeaningAnswers = incorrectMeaningAnswers
        self.incorrectReadingAnswers = incorrectReadingAnswers
        self.meaningCorrect = meaningCorrect
        self.readingCorrect = readingCorrect
        self.hasReadings = hasReadings
        self.pendingUpdatedAt = pendingUpdatedAt
    }
}

/// Stable Last Answers row that survives process death.
public struct ReviewAttemptSnapshot: Sendable, Codable, Hashable, Identifiable {
    public let id: UUID
    public let assignmentID: Int
    public let subjectID: Int
    public let characters: String
    public let subjectMeaning: String
    public let questionType: String
    public let userAnswer: String
    public let wasCorrect: Bool
    public let timestamp: Date
    public let startingSRSStage: Int?
    public let endingSRSStage: Int?

    public init(
        id: UUID,
        assignmentID: Int,
        subjectID: Int,
        characters: String,
        subjectMeaning: String,
        questionType: String,
        userAnswer: String,
        wasCorrect: Bool,
        timestamp: Date,
        startingSRSStage: Int?,
        endingSRSStage: Int?
    ) {
        self.id = id
        self.assignmentID = assignmentID
        self.subjectID = subjectID
        self.characters = characters
        self.subjectMeaning = subjectMeaning
        self.questionType = questionType
        self.userAnswer = userAnswer
        self.wasCorrect = wasCorrect
        self.timestamp = timestamp
        self.startingSRSStage = startingSRSStage
        self.endingSRSStage = endingSRSStage
    }
}

/// Persisted active-map change needed to keep Undo truthful after relaunch.
public struct ReviewSessionActiveMutationSnapshot: Sendable, Codable, Hashable {
    public let key: ReviewSessionPromptKeySnapshot
    public let previousItem: ReviewSessionQueueEntrySnapshot?
    public let hadPersistedEntry: Bool

    public init(
        key: ReviewSessionPromptKeySnapshot,
        previousItem: ReviewSessionQueueEntrySnapshot?,
        hadPersistedEntry: Bool
    ) {
        self.key = key
        self.previousItem = previousItem
        self.hadPersistedEntry = hadPersistedEntry
    }
}

/// Persisted checkpoint backing the visible Undo control.
public struct ReviewSessionUndoSnapshot: Sendable, Codable, Hashable {
    public let previousPrompt: ReviewSessionQueueEntrySnapshot
    public let previousSessionItem: ReviewSessionProgressSnapshot
    public let restoredQueueItem: ReviewSessionQueueEntrySnapshot
    public let previousAttemptCount: Int
    public let wasComplete: Bool
    public let previousStepCount: Int
    public let previousPromptSource: String?
    public let restoreServedActivePersistence: Bool
    public let activeMutations: [ReviewSessionActiveMutationSnapshot]
    /// Legacy item-only recovery retained for decoding existing snapshots.
    public let removedUnseenItems: [ReviewSessionQueueEntrySnapshot]
    public let removedUnseenPositions: [ReviewSessionIndexedQueueEntrySnapshot]?
    public let previousReadyOrder: [ReviewSessionPromptKeySnapshot]?
    public let previousDelayedOrder: [ReviewSessionPromptKeySnapshot]?

    public init(
        previousPrompt: ReviewSessionQueueEntrySnapshot,
        previousSessionItem: ReviewSessionProgressSnapshot,
        restoredQueueItem: ReviewSessionQueueEntrySnapshot,
        previousAttemptCount: Int,
        wasComplete: Bool,
        previousStepCount: Int,
        previousPromptSource: String?,
        restoreServedActivePersistence: Bool,
        activeMutations: [ReviewSessionActiveMutationSnapshot],
        removedUnseenItems: [ReviewSessionQueueEntrySnapshot],
        removedUnseenPositions: [ReviewSessionIndexedQueueEntrySnapshot]? = nil,
        previousReadyOrder: [ReviewSessionPromptKeySnapshot]? = nil,
        previousDelayedOrder: [ReviewSessionPromptKeySnapshot]? = nil
    ) {
        self.previousPrompt = previousPrompt
        self.previousSessionItem = previousSessionItem
        self.restoredQueueItem = restoredQueueItem
        self.previousAttemptCount = previousAttemptCount
        self.wasComplete = wasComplete
        self.previousStepCount = previousStepCount
        self.previousPromptSource = previousPromptSource
        self.restoreServedActivePersistence = restoreServedActivePersistence
        self.activeMutations = activeMutations
        self.removedUnseenItems = removedUnseenItems
        self.removedUnseenPositions = removedUnseenPositions
        self.previousReadyOrder = previousReadyOrder
        self.previousDelayedOrder = previousDelayedOrder
    }
}

/// Complete local subject resources required to rebuild an actionable Review
/// session without consulting a repository. This envelope is versioned
/// independently from the containing session so either schema can fail closed.
public struct ReviewSessionLocalResourceBundle: Sendable, Codable, Hashable {
    public static let currentVersion = 1

    public let version: Int
    public let subjects: [SubjectSnapshot]

    public init(
        version: Int = Self.currentVersion,
        subjects: [SubjectSnapshot]
    ) {
        self.version = version
        self.subjects = subjects
    }
}

/// Versioned envelope for every visible and actionable Review-session state.
public struct ReviewSessionSnapshot: Sendable, Codable, Hashable {
    public static let legacyVersion = 1
    public static let currentVersion = 2

    public static func isKnownVersion(_ version: Int) -> Bool {
        version == legacyVersion || version == currentVersion
    }

    public let version: Int
    public let state: String
    public let stateMessage: String?
    public let phase: String
    public let queuePolicy: String
    public let currentItem: ReviewSessionQueueEntrySnapshot?
    public let currentPromptSource: String?
    public let unseenQueue: [ReviewSessionQueueEntrySnapshot]
    public let activeQueue: [ReviewSessionQueueEntrySnapshot]
    public let readyOrder: [ReviewSessionPromptKeySnapshot]
    /// Exact insertion order for active prompts that have not reached their wake step.
    public let delayedOrder: [ReviewSessionPromptKeySnapshot]?
    public let sessionItems: [ReviewSessionProgressSnapshot]
    public let stepCount: Int
    public let userAnswer: String
    public let lastAnswerCorrect: Bool?
    public let answerFeedbackHint: String?
    public let submissionError: String?
    public let retryAvailableAt: Date?
    public let pendingCommitAssignmentID: Int?
    public let attemptHistory: [ReviewAttemptSnapshot]
    public let undo: ReviewSessionUndoSnapshot?
    public let canUndo: Bool
    public let isRetryingUndoPersistence: Bool
    public let isWrapUpEnabled: Bool
    public let wrapUpRemainingCount: Int
    /// Stable whole-subject batch membership. Missing in older counter-only sessions.
    public let wrapUpAssignmentIDs: [Int]?
    public let timerModeEnabled: Bool
    public let pendingHalfCompletionCount: Int
    public let pronunciationRandomOffset: Int
    /// SplitMix64 state after the visible prompt was selected. Missing in older sessions.
    public let queueRandomState: UInt64?
    /// Complete local-only resources for future-deadline restoration. Optional
    /// so legacy snapshots still decode and can be rejected by version.
    public let localResourceBundle: ReviewSessionLocalResourceBundle?
    /// Preserved historical attempts must never receive a replacement interval's result.
    public let quarantinedAttemptIDs: [UUID]?
    /// Durable across a crash between archiving and rebuilding the available queue.
    public let needsQueueRebuildAfterQuarantine: Bool?
    public let savedAt: Date

    public init(
        version: Int = Self.currentVersion,
        state: String,
        stateMessage: String? = nil,
        phase: String,
        queuePolicy: String,
        currentItem: ReviewSessionQueueEntrySnapshot?,
        currentPromptSource: String?,
        unseenQueue: [ReviewSessionQueueEntrySnapshot],
        activeQueue: [ReviewSessionQueueEntrySnapshot],
        readyOrder: [ReviewSessionPromptKeySnapshot],
        delayedOrder: [ReviewSessionPromptKeySnapshot]? = nil,
        sessionItems: [ReviewSessionProgressSnapshot],
        stepCount: Int,
        userAnswer: String,
        lastAnswerCorrect: Bool?,
        answerFeedbackHint: String?,
        submissionError: String?,
        retryAvailableAt: Date?,
        pendingCommitAssignmentID: Int?,
        attemptHistory: [ReviewAttemptSnapshot],
        undo: ReviewSessionUndoSnapshot?,
        canUndo: Bool,
        isRetryingUndoPersistence: Bool,
        isWrapUpEnabled: Bool,
        wrapUpRemainingCount: Int,
        wrapUpAssignmentIDs: [Int]? = nil,
        timerModeEnabled: Bool,
        pendingHalfCompletionCount: Int,
        pronunciationRandomOffset: Int,
        queueRandomState: UInt64? = nil,
        localResourceBundle: ReviewSessionLocalResourceBundle? = nil,
        quarantinedAttemptIDs: [UUID]? = nil,
        needsQueueRebuildAfterQuarantine: Bool? = nil,
        savedAt: Date
    ) {
        self.version = version
        self.state = state
        self.stateMessage = stateMessage
        self.phase = phase
        self.queuePolicy = queuePolicy
        self.currentItem = currentItem
        self.currentPromptSource = currentPromptSource
        self.unseenQueue = unseenQueue
        self.activeQueue = activeQueue
        self.readyOrder = readyOrder
        self.delayedOrder = delayedOrder
        self.sessionItems = sessionItems
        self.stepCount = stepCount
        self.userAnswer = userAnswer
        self.lastAnswerCorrect = lastAnswerCorrect
        self.answerFeedbackHint = answerFeedbackHint
        self.submissionError = submissionError
        self.retryAvailableAt = retryAvailableAt
        self.pendingCommitAssignmentID = pendingCommitAssignmentID
        self.attemptHistory = attemptHistory
        self.undo = undo
        self.canUndo = canUndo
        self.isRetryingUndoPersistence = isRetryingUndoPersistence
        self.isWrapUpEnabled = isWrapUpEnabled
        self.wrapUpRemainingCount = wrapUpRemainingCount
        self.wrapUpAssignmentIDs = wrapUpAssignmentIDs
        self.timerModeEnabled = timerModeEnabled
        self.pendingHalfCompletionCount = pendingHalfCompletionCount
        self.pronunciationRandomOffset = pronunciationRandomOffset
        self.queueRandomState = queueRandomState
        self.localResourceBundle = localResourceBundle
        self.quarantinedAttemptIDs = quarantinedAttemptIDs
        self.needsQueueRebuildAfterQuarantine = needsQueueRebuildAfterQuarantine
        self.savedAt = savedAt
    }

    public static func empty(version: Int = currentVersion) -> ReviewSessionSnapshot {
        ReviewSessionSnapshot(
            version: version,
            state: "idle",
            phase: "answering",
            queuePolicy: "normal",
            currentItem: nil,
            currentPromptSource: nil,
            unseenQueue: [],
            activeQueue: [],
            readyOrder: [],
            sessionItems: [],
            stepCount: 0,
            userAnswer: "",
            lastAnswerCorrect: nil,
            answerFeedbackHint: nil,
            submissionError: nil,
            retryAvailableAt: nil,
            pendingCommitAssignmentID: nil,
            attemptHistory: [],
            undo: nil,
            canUndo: false,
            isRetryingUndoPersistence: false,
            isWrapUpEnabled: false,
            wrapUpRemainingCount: 0,
            timerModeEnabled: false,
            pendingHalfCompletionCount: 0,
            pronunciationRandomOffset: 0,
            localResourceBundle: nil,
            savedAt: .distantPast
        )
    }
}

/// Fail-closed validation errors for local-only Review session restoration.
public enum ReviewSessionLocalResourceError: LocalizedError, Equatable, Sendable {
    case unsupportedSnapshotVersion(Int)
    case invalidBundle(String)
    case journalSessionMismatch(String)

    public var errorDescription: String? {
        switch self {
        case .unsupportedSnapshotVersion(let version):
            "Review session version \(version) cannot use the local subject bundle."
        case .invalidBundle(let reason):
            "The saved Review local subject bundle \(reason)."
        case .journalSessionMismatch(let reason):
            "The saved Review journal does not match the session \(reason)."
        }
    }
}

public extension ReviewSessionSnapshot {
    /// Verifies that a separately persisted pending/mutation pair points to the
    /// same assignment, subject, and type as the saved session. This boundary is
    /// independent from full bundle/session validation so legacy cooldown
    /// projections can remain read-only without trusting cross-wired journals.
    func validatePendingRecoveryIdentity(
        assignmentID: Int,
        subjectID: Int,
        subjectType: String
    ) throws {
        guard pendingCommitAssignmentID == assignmentID,
              SubjectType(rawValue: subjectType) != nil else {
            throw ReviewSessionLocalResourceError.journalSessionMismatch(
                "pending assignment identity"
            )
        }

        var matchedReference = false
        func validate(
            assignment referenceAssignmentID: Int,
            subject referenceSubjectID: Int,
            type referenceSubjectType: String?
        ) throws {
            guard referenceAssignmentID == assignmentID else { return }
            matchedReference = true
            guard referenceSubjectID == subjectID,
                  referenceSubjectType == nil || referenceSubjectType == subjectType else {
                throw ReviewSessionLocalResourceError.journalSessionMismatch(
                    "assignment \(assignmentID) subject identity"
                )
            }
        }

        func validate(_ item: ReviewSessionQueueEntrySnapshot) throws {
            try validate(
                assignment: item.assignmentID,
                subject: item.subjectID,
                type: item.subjectType
            )
        }

        for item in (currentItem.map { [$0] } ?? []) + unseenQueue + activeQueue {
            try validate(item)
        }
        for progress in sessionItems {
            try validate(
                assignment: progress.assignmentID,
                subject: progress.subjectID,
                type: progress.subjectType
            )
        }
        for attempt in attemptHistory {
            try validate(
                assignment: attempt.assignmentID,
                subject: attempt.subjectID,
                type: nil
            )
        }
        if let undo {
            try validate(undo.previousPrompt)
            try validate(undo.restoredQueueItem)
            try validate(
                assignment: undo.previousSessionItem.assignmentID,
                subject: undo.previousSessionItem.subjectID,
                type: undo.previousSessionItem.subjectType
            )
            for mutation in undo.activeMutations {
                if let previousItem = mutation.previousItem {
                    try validate(previousItem)
                }
            }
            for item in undo.removedUnseenItems {
                try validate(item)
            }
            for item in undo.removedUnseenPositions ?? [] {
                try validate(item.item)
            }
        }
        guard matchedReference else {
            throw ReviewSessionLocalResourceError.journalSessionMismatch(
                "because assignment \(assignmentID) is unreferenced"
            )
        }

        if let localResourceBundle {
            let matchingSubjects = localResourceBundle.subjects.filter { $0.id == subjectID }
            guard matchingSubjects.count == 1,
                  matchingSubjects[0].object == subjectType else {
                throw ReviewSessionLocalResourceError.journalSessionMismatch(
                    "assignment \(assignmentID) bundle identity"
                )
            }
        } else if version == Self.currentVersion {
            throw ReviewSessionLocalResourceError.journalSessionMismatch(
                "assignment \(assignmentID) bundle identity"
            )
        }
    }

    /// Returns the exact local subject map only after the session and bundle
    /// agree structurally. No repository or transport is consulted.
    func validatedLocalSubjects() throws -> [Int: SubjectSnapshot] {
        guard version == Self.currentVersion else {
            throw ReviewSessionLocalResourceError.unsupportedSnapshotVersion(version)
        }
        guard let localResourceBundle else {
            throw ReviewSessionLocalResourceError.invalidBundle("is missing")
        }
        guard localResourceBundle.version == ReviewSessionLocalResourceBundle.currentVersion else {
            throw ReviewSessionLocalResourceError.invalidBundle(
                "has unsupported version \(localResourceBundle.version)"
            )
        }
        var subjectsByID: [Int: SubjectSnapshot] = [:]
        for subject in localResourceBundle.subjects {
            guard subjectsByID[subject.id] == nil else {
                throw ReviewSessionLocalResourceError.invalidBundle(
                    "repeats subject \(subject.id)"
                )
            }
            guard Self.isCompleteLocalReviewSubject(subject) else {
                throw ReviewSessionLocalResourceError.invalidBundle(
                    "has incomplete subject \(subject.id)"
                )
            }
            subjectsByID[subject.id] = subject
        }

        var subjectTypeByID: [Int: String] = [:]
        var subjectIDByAssignmentID: [Int: Int] = [:]
        var readingSubjectIDs = Set<Int>()
        func require(
            assignmentID: Int,
            subjectID: Int,
            subjectType: String,
            questionType: String? = nil
        ) throws {
            if let questionType, !["Meaning", "Reading"].contains(questionType) {
                throw ReviewSessionLocalResourceError.invalidBundle(
                    "contains an unsupported question type"
                )
            }
            guard SubjectType(rawValue: subjectType) != nil,
                  subjectIDByAssignmentID[assignmentID, default: subjectID] == subjectID,
                  subjectTypeByID[subjectID, default: subjectType] == subjectType else {
                throw ReviewSessionLocalResourceError.invalidBundle(
                    "conflicts for assignment \(assignmentID)"
                )
            }
            subjectIDByAssignmentID[assignmentID] = subjectID
            subjectTypeByID[subjectID] = subjectType
            if questionType == "Reading" {
                readingSubjectIDs.insert(subjectID)
            }
        }

        func require(_ item: ReviewSessionQueueEntrySnapshot) throws {
            try require(
                assignmentID: item.assignmentID,
                subjectID: item.subjectID,
                subjectType: item.subjectType,
                questionType: item.questionType
            )
        }

        for item in (currentItem.map { [$0] } ?? []) + unseenQueue + activeQueue {
            try require(item)
        }
        for progress in sessionItems {
            try require(
                assignmentID: progress.assignmentID,
                subjectID: progress.subjectID,
                subjectType: progress.subjectType
            )
        }

        for attempt in attemptHistory {
            guard let subject = subjectsByID[attempt.subjectID] else {
                throw ReviewSessionLocalResourceError.invalidBundle(
                    "conflicts for assignment \(attempt.assignmentID)"
                )
            }
            try require(
                assignmentID: attempt.assignmentID,
                subjectID: attempt.subjectID,
                subjectType: subject.object,
                questionType: attempt.questionType
            )
        }

        if let undo {
            try require(undo.previousPrompt)
            try require(undo.restoredQueueItem)
            try require(
                assignmentID: undo.previousSessionItem.assignmentID,
                subjectID: undo.previousSessionItem.subjectID,
                subjectType: undo.previousSessionItem.subjectType
            )
            for mutation in undo.activeMutations {
                if let previousItem = mutation.previousItem {
                    try require(previousItem)
                }
            }
            for item in undo.removedUnseenItems {
                try require(item)
            }
            for item in undo.removedUnseenPositions ?? [] {
                try require(item.item)
            }
        }

        if let pendingCommitAssignmentID,
           subjectIDByAssignmentID[pendingCommitAssignmentID] == nil {
            throw ReviewSessionLocalResourceError.invalidBundle(
                "does not contain pending assignment \(pendingCommitAssignmentID)"
            )
        }

        guard Set(subjectsByID.keys) == Set(subjectTypeByID.keys) else {
            throw ReviewSessionLocalResourceError.invalidBundle(
                "does not exactly cover the saved session"
            )
        }
        for (subjectID, subjectType) in subjectTypeByID {
            guard let subject = subjectsByID[subjectID],
                  subject.object == subjectType,
                  !readingSubjectIDs.contains(subjectID) || !subject.acceptedReadings.isEmpty else {
                throw ReviewSessionLocalResourceError.invalidBundle(
                    "has incompatible subject \(subjectID)"
                )
            }
        }
        return subjectsByID
    }

    private static func isCompleteLocalReviewSubject(_ subject: SubjectSnapshot) -> Bool {
        guard subject.id > 0,
              SubjectType(rawValue: subject.object) != nil,
              !subject.slug.isEmpty,
              subject.level > 0,
              !subject.meanings.isEmpty,
              subject.meanings.contains(where: \.primary),
              !subject.acceptedMeanings.isEmpty else {
            return false
        }
        if subject.object == SubjectType.radical.rawValue {
            return subject.characters?.isEmpty == false || !subject.characterImages.isEmpty
        }
        return subject.characters?.isEmpty == false &&
            !subject.readings.isEmpty &&
            subject.readings.contains(where: \.primary) &&
            !subject.acceptedReadings.isEmpty
    }
}

/// One pending-progress change committed as part of a Review Undo transaction.
public enum ReviewPendingProgressMutation: Sendable, Equatable {
    case upsert(PendingReviewSnapshot)
    case delete(assignmentID: Int)
}

/// Sendable snapshot of user study material (synonyms + notes).
public struct StudyMaterialSnapshot: Sendable, Hashable, Identifiable {
    public let subjectID: Int
    public let meaningNote: String?
    public let readingNote: String?
    public let meaningSynonyms: [String]
    public let updatedAt: Date

    public var id: Int { subjectID }

    public init(
        subjectID: Int,
        meaningNote: String?,
        readingNote: String?,
        meaningSynonyms: [String],
        updatedAt: Date
    ) {
        self.subjectID = subjectID
        self.meaningNote = meaningNote
        self.readingNote = readingNote
        self.meaningSynonyms = meaningSynonyms
        self.updatedAt = updatedAt
    }
}

/// Aggregate assignment counts using WaniKani's public SRS stage groups.
public struct SRSStageCounts: Sendable, Hashable {
    public let apprentice: Int
    public let guru: Int
    public let master: Int
    public let enlightened: Int
    public let burned: Int

    public init(apprentice: Int, guru: Int, master: Int, enlightened: Int, burned: Int) {
        self.apprentice = apprentice
        self.guru = guru
        self.master = master
        self.enlightened = enlightened
        self.burned = burned
    }

    public static let empty = SRSStageCounts(
        apprentice: 0,
        guru: 0,
        master: 0,
        enlightened: 0,
        burned: 0
    )
}

/// Permanent Guru-or-beyond progress for one current-level subject category.
public struct DashboardItemProgress: Sendable, Hashable {
    public let passed: Int
    public let total: Int

    public init(passed: Int, total: Int) {
        self.passed = passed
        self.total = total
    }

    public static let empty = DashboardItemProgress(passed: 0, total: 0)
}

/// The local, data-backed progress widgets displayed on Today.
public struct DashboardProgressSnapshot: Sendable, Hashable {
    public let currentLevel: Int?
    public let radicalProgress: DashboardItemProgress
    public let kanjiProgress: DashboardItemProgress
    public private(set) var requiredKanji: Int?
    public let vocabularyProgress: DashboardItemProgress
    public let srsStageCounts: SRSStageCounts
    public let reviewsCompletedToday: Int
    public let reviewsCompletedPreviousDay: Int

    public init(
        currentLevel: Int?,
        radicalProgress: DashboardItemProgress,
        kanjiProgress: DashboardItemProgress,
        vocabularyProgress: DashboardItemProgress,
        srsStageCounts: SRSStageCounts,
        reviewsCompletedToday: Int,
        reviewsCompletedPreviousDay: Int
    ) {
        self.currentLevel = currentLevel
        self.radicalProgress = radicalProgress
        self.kanjiProgress = kanjiProgress
        self.vocabularyProgress = vocabularyProgress
        self.srsStageCounts = srsStageCounts
        self.reviewsCompletedToday = reviewsCompletedToday
        self.reviewsCompletedPreviousDay = reviewsCompletedPreviousDay
    }

    public init(
        currentLevel: Int?,
        currentLevelSubjects: [SubjectSnapshot],
        assignments: [AssignmentSnapshot],
        dailyReviewCounts: [Date: Int],
        now: Date,
        calendar: Calendar = .current,
        hiddenSubjectIDs: Set<Int> = [],
        expectedKanjiIDs: Set<Int>? = nil
    ) {
        var excludedIDs = hiddenSubjectIDs
        let visibleAssignments = assignments.filter {
            if $0.hidden { excludedIDs.insert($0.subjectID) }
            return !$0.hidden
        }
        let assignmentsBySubjectID = Dictionary(
            visibleAssignments.map { ($0.subjectID, $0) },
            uniquingKeysWith: { existing, _ in existing }
        )

        func progress(for object: String) -> DashboardItemProgress {
            let subjects = currentLevelSubjects.filter { $0.object == object }
            let passed = subjects.count { subject in
                assignmentsBySubjectID[subject.id]?.passedAt != nil
            }
            return DashboardItemProgress(passed: passed, total: subjects.count)
        }

        let kanji = CurrentLevelKanji(
            level: currentLevel, subjects: currentLevelSubjects, assignments: assignmentsBySubjectID,
            excludedIDs: excludedIDs, expectedIDs: expectedKanjiIDs, now: now
        )
        let today = calendar.startOfDay(for: now)
        let previousDay = calendar.date(byAdding: .day, value: -1, to: today)

        self.init(
            currentLevel: currentLevel,
            radicalProgress: progress(for: SubjectType.radical.rawValue),
            kanjiProgress: DashboardItemProgress(passed: kanji.progress.completed, total: kanji.progress.total),
            vocabularyProgress: progress(for: SubjectType.vocabulary.rawValue),
            srsStageCounts: SRSStageCounts(
                apprentice: visibleAssignments.count { (1...4).contains($0.srsStage) },
                guru: visibleAssignments.count { (5...6).contains($0.srsStage) },
                master: visibleAssignments.count { $0.srsStage == 7 },
                enlightened: visibleAssignments.count { $0.srsStage == 8 },
                burned: visibleAssignments.count { $0.srsStage == 9 }
            ),
            reviewsCompletedToday: dailyReviewCounts[today, default: 0],
            reviewsCompletedPreviousDay: previousDay.map { dailyReviewCounts[$0, default: 0] } ?? 0
        )
        requiredKanji = kanji.required
    }

    public static let empty = DashboardProgressSnapshot(
        currentLevel: nil,
        radicalProgress: .empty,
        kanjiProgress: .empty,
        vocabularyProgress: .empty,
        srsStageCounts: .empty,
        reviewsCompletedToday: 0,
        reviewsCompletedPreviousDay: 0
    )
}

public enum ExtraStudyMode: String, CaseIterable, Sendable, Hashable, Identifiable {
    case recentLessons
    case recentMistakes
    case burnedItems

    public var id: String { rawValue }
}

/// Read-only Extra Study queues derived from the local WaniKani cache.
public struct ExtraStudySnapshot: Sendable, Hashable {
    public let recentLessons: [SubjectSnapshot]
    public let recentMistakes: [SubjectSnapshot]
    public let burnedItems: [SubjectSnapshot]
    /// Earliest instant when the current Recent Mistakes set can change from time passage alone.
    public let recentMistakesValidUntil: Date?

    public init(
        recentLessons: [SubjectSnapshot],
        recentMistakes: [SubjectSnapshot],
        burnedItems: [SubjectSnapshot],
        recentMistakesValidUntil: Date? = nil
    ) {
        self.recentLessons = recentLessons
        self.recentMistakes = recentMistakes
        self.burnedItems = burnedItems
        self.recentMistakesValidUntil = recentMistakesValidUntil
    }

    public static let empty = ExtraStudySnapshot(
        recentLessons: [],
        recentMistakes: [],
        burnedItems: []
    )

    public func subjects(for mode: ExtraStudyMode) -> [SubjectSnapshot] {
        switch mode {
        case .recentLessons: recentLessons
        case .recentMistakes: recentMistakes
        case .burnedItems: burnedItems
        }
    }
}

/// A lesson subject paired with the assignment that must be started after its quiz.
public struct LessonQueueItemSnapshot: Sendable, Identifiable, Hashable {
    public let assignmentID: Int
    public let subject: SubjectSnapshot

    public var id: Int {
        assignmentID
    }

    public init(assignmentID: Int, subject: SubjectSnapshot) {
        self.assignmentID = assignmentID
        self.subject = subject
    }
}

// MARK: - Conversion Extensions

extension SubjectSnapshot {
    init(from persistent: PersistentSubject) {
        let decoder = JSONDecoder()
        self.id = persistent.id
        self.object = persistent.object
        self.characters = persistent.characters
        self.characterImages = persistent.characterImagesJSON.flatMap {
            try? decoder.decode([CharacterImage].self, from: $0)
        } ?? []
        self.slug = persistent.slug
        self.level = persistent.level
        self.lessonPosition = persistent.lessonPosition
        self.documentURL = persistent.documentURL
        self.meanings = persistent.meanings.map { MeaningSnapshot(from: $0) }
        self.readings = persistent.readings.map { ReadingSnapshot(from: $0) }
        self.meaningMnemonic = persistent.meaningMnemonic
        self.meaningHint = persistent.meaningHint
        self.readingMnemonic = persistent.readingMnemonic
        self.readingHint = persistent.readingHint
        self.auxiliaryMeanings = persistent.auxiliaryMeaningsJSON.flatMap { try? decoder.decode([AuxiliaryMeaning].self, from: $0) } ?? []
        self.contextSentences = persistent.contextSentencesJSON.flatMap { try? decoder.decode([ContextSentence].self, from: $0) } ?? []
        self.pronunciationAudios = persistent.pronunciationAudiosJSON.flatMap { try? decoder.decode([PronunciationAudio].self, from: $0) } ?? []
        self.componentSubjectIDs = persistent.componentSubjectIDsJSON.flatMap { try? decoder.decode([Int].self, from: $0) } ?? []
        self.amalgamationSubjectIDs = persistent.amalgamationSubjectIDsJSON.flatMap { try? decoder.decode([Int].self, from: $0) } ?? []
        self.visuallySimilarSubjectIDs = persistent.visuallySimilarSubjectIDsJSON.flatMap { try? decoder.decode([Int].self, from: $0) } ?? []
        self.partsOfSpeech = persistent.partsOfSpeechJSON.flatMap { try? decoder.decode([String].self, from: $0) } ?? []
        self.catalogState = nil
    }
}

extension MeaningSnapshot {
    init(from persistent: PersistentMeaning) {
        self.meaning = persistent.meaning
        self.primary = persistent.primary
        self.acceptedAnswer = persistent.acceptedAnswer
    }
}

extension ReadingSnapshot {
    init(from persistent: PersistentReading) {
        self.reading = persistent.reading
        self.primary = persistent.primary
        self.acceptedAnswer = persistent.acceptedAnswer
        self.type = persistent.type
    }
}

extension AssignmentSnapshot {
    init(from persistent: PersistentAssignment) {
        self.id = persistent.id
        self.subjectID = persistent.subjectID
        self.subjectType = SubjectType(rawValue: persistent.subjectType) ?? .radical
        self.srsStage = persistent.srsStage
        self.availableAt = persistent.availableAt
        self.unlockedAt = persistent.unlockedAt
        self.startedAt = persistent.startedAt
        self.passedAt = persistent.passedAt
        self.burnedAt = persistent.burnedAt
        self.hidden = persistent.hidden
    }
}

extension PendingReviewSnapshot {
    init(from persistent: PersistentPendingReview) {
        self.assignmentID = persistent.assignmentID
        self.subjectID = persistent.subjectID
        self.subjectType = persistent.subjectType
        self.hasReadings = persistent.hasReadings
        self.meaningCompleted = persistent.meaningCompleted
        self.readingCompleted = persistent.readingCompleted
        self.incorrectMeaningAnswers = persistent.incorrectMeaningAnswers
        self.incorrectReadingAnswers = persistent.incorrectReadingAnswers
        self.updatedAt = persistent.updatedAt
        self.originalAvailableAt = persistent.originalAvailableAt
        self.originalSRSStage = persistent.originalSRSStage
    }
}

extension StudyMaterialSnapshot {
    init(from persistent: PersistentStudyMaterial) {
        self.subjectID = persistent.subjectID
        self.meaningNote = persistent.meaningNote
        self.readingNote = persistent.readingNote
        self.meaningSynonyms = persistent.meaningSynonyms
        self.updatedAt = persistent.updatedAt
    }
}

extension ActiveQueueItemSnapshot {
    init(from persistent: PersistentCompanionQueueItem) {
        self.assignmentID = persistent.assignmentID
        self.subjectID = persistent.subjectID
        self.subjectType = persistent.subjectType
        self.questionType = persistent.questionType
    }
}
