import Foundation

/// A closed Review-recovery state that must fail closed before any user action.
public enum HermeticFixtureReviewRecoveryScript:
    String, Codable, CaseIterable, Hashable, Sendable
{
    case acceptedCooldownPairWithOrphanJournal
}

/// Actions a Review recovery card could otherwise expose.
public enum HermeticFixtureReviewRecoveryAction: String, Codable, Hashable, Sendable {
    case finishOnDevice
    case submitReview
    case checkStatus
    case retrySubmission
}

/// Why a Review recovery journal cannot expose an action.
public enum HermeticFixtureReviewRecoveryBlocker: Equatable, Sendable {
    case invalidJournal(assignmentID: Int?)
}

/// The action boundary produced after validating every durable Review journal row.
public enum HermeticFixtureReviewRecoveryActionGate: Equatable, Sendable {
    case permitted(Set<HermeticFixtureReviewRecoveryAction>)
    case failClosed(HermeticFixtureReviewRecoveryBlocker)
}

/// Actual WaniKaniCore snapshots for one deterministic, fixture-only Review recovery run.
///
/// The dictionaries intentionally preserve both the valid accepted pair and the orphan
/// mutation. A root adapter must inject these values into fixture-owned storage only.
public struct HermeticFixtureReviewRecoveryState: Equatable, Sendable {
    public let referenceDate: Date
    public let pendingReviews: [Int: PendingReviewSnapshot]
    public let mutations: [Int: ReviewMutationSnapshot]
    public let session: ReviewSessionSnapshot

    public init(
        referenceDate: Date,
        pendingReviews: [Int: PendingReviewSnapshot],
        mutations: [Int: ReviewMutationSnapshot],
        session: ReviewSessionSnapshot
    ) {
        self.referenceDate = referenceDate
        self.pendingReviews = pendingReviews
        self.mutations = mutations
        self.session = session
    }
}

/// Persistent one-shot consumption state for a run-and-account scoped script.
public struct HermeticFixtureReviewRecoveryConsumptionState: Equatable, Sendable {
    public let consumed: Int
    public let remaining: Int

    public init(consumed: Int, remaining: Int) {
        self.consumed = consumed
        self.remaining = remaining
    }
}

/// The result of asking the platform for the Review-recovery seed.
public struct HermeticFixtureReviewRecoveryExecutionResult: Equatable, Sendable {
    public let script: HermeticFixtureReviewRecoveryScript
    public let state: HermeticFixtureReviewRecoveryState
    public let actionGate: HermeticFixtureReviewRecoveryActionGate
    public let newlyConsumed: Bool
    public let consumption: HermeticFixtureReviewRecoveryConsumptionState

    public init(
        script: HermeticFixtureReviewRecoveryScript,
        state: HermeticFixtureReviewRecoveryState,
        actionGate: HermeticFixtureReviewRecoveryActionGate,
        newlyConsumed: Bool,
        consumption: HermeticFixtureReviewRecoveryConsumptionState
    ) {
        self.script = script
        self.state = state
        self.actionGate = actionGate
        self.newlyConsumed = newlyConsumed
        self.consumption = consumption
    }
}

/// Closed Review lifecycle boundaries that need deterministic local failure or transition state.
public enum HermeticFixtureReviewLifecycleScript:
    String, Codable, CaseIterable, Hashable, Sendable
{
    case acceptedFinalizationWriteFailsOnce
    /// Reserved but unavailable until root can pass non-forgeable Review proof authority.
    ///
    /// The safe adapter must accept the opaque `ReviewSessionEffectDrainProof` directly from
    /// the retained Review lifecycle, verify that the same lifecycle owns it and is still the
    /// current root scope, and bind it to the transition coordinator's exact closed generation
    /// after every Review effect has drained. Raw generations, counters, and Boolean claims are
    /// not proof and must never unlock this script.
    case generationTransitionRequiresExactBinding
}

/// The only local operations exposed by Review lifecycle scripts.
public enum HermeticFixtureReviewLifecycleOperation: String, Equatable, Sendable {
    case acceptedFinalizationPersistence
    case generationTransitionBinding
}

/// Fail-closed request-contract errors for Review lifecycle scripts.
public enum HermeticFixtureReviewLifecycleContractError: Error, Equatable, Sendable {
    case unsupportedOperation(
        script: HermeticFixtureReviewLifecycleScript,
        operation: HermeticFixtureReviewLifecycleOperation
    )
    case acceptedFinalizationJournalMismatch
    case acceptedFinalizationSessionMismatch
    case acceptedFinalizationNotAccepted
    case durableBindingMismatch
}

/// Complete fixture-owned Review journal presented at the local-finalization boundary.
///
/// The executor validates every pending and mutation row before advancing the fail-once
/// script. Accepting only the visible pair would let an orphan elsewhere in the journal
/// bypass the same fail-closed boundary used by recovery UI.
public struct HermeticFixtureReviewAcceptedFinalizationRequest: Equatable, Sendable {
    public let journal: HermeticFixtureReviewRecoveryState
    public let finalSession: ReviewSessionSnapshot

    public init(
        journal: HermeticFixtureReviewRecoveryState,
        finalSession: ReviewSessionSnapshot
    ) {
        self.journal = journal
        self.finalSession = finalSession
    }
}

/// Local terminal state. No case represents a Review POST or reconciliation request.
public enum HermeticFixtureReviewLifecycleTerminal: Equatable, Sendable {
    case writeFailedLocally
    case persisted
    case alreadyPersisted
}

/// One bounded Review lifecycle execution within a fixture run and account.
public struct HermeticFixtureReviewLifecycleExecutionResult: Equatable, Sendable {
    public let script: HermeticFixtureReviewLifecycleScript
    public let terminal: HermeticFixtureReviewLifecycleTerminal
    public let attemptCount: Int
    public let recoveryAction: HermeticFixtureReviewRecoveryAction?

    public init(
        script: HermeticFixtureReviewLifecycleScript,
        terminal: HermeticFixtureReviewLifecycleTerminal,
        attemptCount: Int,
        recoveryAction: HermeticFixtureReviewRecoveryAction? = nil
    ) {
        self.script = script
        self.terminal = terminal
        self.attemptCount = attemptCount
        self.recoveryAction = recoveryAction
    }
}

/// Redacted durable progress for the run/account-scoped fixture transaction.
public struct HermeticFixtureReviewLifecycleConsumptionState: Equatable, Sendable {
    public let attemptCount: Int

    public init(attemptCount: Int) {
        self.attemptCount = attemptCount
    }
}

/// Redacted in-memory record of a local fixture boundary execution.
public struct HermeticFixtureReviewLifecycleMutationRecord: Equatable, Sendable {
    public let script: HermeticFixtureReviewLifecycleScript
    public let operation: HermeticFixtureReviewLifecycleOperation
    public let terminal: HermeticFixtureReviewLifecycleTerminal
    public let attemptCount: Int
    public let assignmentID: Int?
    public let createdAt: Date?

    init(
        script: HermeticFixtureReviewLifecycleScript,
        operation: HermeticFixtureReviewLifecycleOperation,
        terminal: HermeticFixtureReviewLifecycleTerminal,
        attemptCount: Int,
        assignmentID: Int? = nil,
        createdAt: Date? = nil
    ) {
        self.script = script
        self.operation = operation
        self.terminal = terminal
        self.attemptCount = attemptCount
        self.assignmentID = assignmentID
        self.createdAt = createdAt
    }
}

/// Process-local mutation evidence. Reconstruction can share this recorder explicitly.
public actor HermeticFixtureReviewLifecycleMutationRecorder {
    private var recorded: [HermeticFixtureReviewLifecycleMutationRecord] = []

    public init() {}

    func record(_ value: HermeticFixtureReviewLifecycleMutationRecord) {
        recorded.append(value)
    }

    public func records() -> [HermeticFixtureReviewLifecycleMutationRecord] {
        recorded
    }
}

/// Review lifecycle scripts categorically reject external transport.
public enum HermeticFixtureReviewLifecycleIsolation {
    public static let networkRequestPolicy: NetworkRequestPolicy = .denyAll
}

public extension HermeticFixtureReviewLifecycleScript {
    /// Builds the coherent pre-finalization journal used by the accepted-write fixture.
    ///
    /// This is fixed local data only. It performs no authentication, persistence,
    /// repository, singleton, Keychain, or transport access.
    func makeAcceptedFinalizationRecoveryJournal()
        throws -> HermeticFixtureReviewRecoveryState {
        guard self == .acceptedFinalizationWriteFailsOnce else {
            throw HermeticFixtureReviewLifecycleContractError.unsupportedOperation(
                script: self,
                operation: .acceptedFinalizationPersistence
            )
        }
        let state = HermeticFixtureReviewRecoveryScript
            .acceptedCooldownPairWithOrphanJournal
            .makeDeterministicState()
        guard let assignmentID = state.session.pendingCommitAssignmentID,
              let pending = state.pendingReviews[assignmentID],
              let mutation = state.mutations[assignmentID] else {
            throw HermeticFixtureReviewLifecycleContractError
                .acceptedFinalizationJournalMismatch
        }
        return HermeticFixtureReviewRecoveryState(
            referenceDate: state.referenceDate,
            pendingReviews: [assignmentID: pending],
            mutations: [assignmentID: mutation],
            session: state.session
        )
    }
}

/// Pure validation performed before durable attempt state or mutation evidence changes.
public enum HermeticFixtureReviewLifecycleRequestValidator {
    public static func validateAcceptedFinalization(
        _ request: HermeticFixtureReviewAcceptedFinalizationRequest
    ) throws {
        try validateAcceptedRecoveryJournal(request.journal)
        guard let assignmentID = request.journal.session.pendingCommitAssignmentID,
              let pending = request.journal.pendingReviews[assignmentID],
              let mutation = request.journal.mutations[assignmentID],
              let acceptedReview = mutation.acceptedResult?.review else {
            throw HermeticFixtureReviewLifecycleContractError
                .acceptedFinalizationSessionMismatch
        }
        let expectedFinalSession = try makeExpectedFinalSession(
            from: request.journal.session,
            assignmentID: assignmentID,
            acceptedReview: acceptedReview
        )
        guard hermeticFixtureReviewSessionsMatchExceptSavedAt(
            request.finalSession,
            expectedFinalSession
        ) else {
            throw HermeticFixtureReviewLifecycleContractError
                .acceptedFinalizationSessionMismatch
        }
        if request.finalSession.localResourceBundle != nil {
            do {
                let subjects = try request.finalSession.validatedLocalSubjects()
                guard subjects[pending.subjectID]?.object == pending.subjectType else {
                    throw HermeticFixtureReviewLifecycleContractError
                        .acceptedFinalizationSessionMismatch
                }
            } catch let error as HermeticFixtureReviewLifecycleContractError {
                throw error
            } catch {
                throw HermeticFixtureReviewLifecycleContractError
                    .acceptedFinalizationSessionMismatch
            }
        }
    }

    private static func makeExpectedFinalSession(
        from recoverySession: ReviewSessionSnapshot,
        assignmentID: Int,
        acceptedReview: Review
    ) throws -> ReviewSessionSnapshot {
        var matchedAttempt = false
        let projectedHistory = recoverySession.attemptHistory.map { attempt in
            guard attempt.assignmentID == assignmentID else { return attempt }
            matchedAttempt = true
            return ReviewAttemptSnapshot(
                id: attempt.id,
                assignmentID: attempt.assignmentID,
                subjectID: attempt.subjectID,
                characters: attempt.characters,
                subjectMeaning: attempt.subjectMeaning,
                questionType: attempt.questionType,
                userAnswer: attempt.userAnswer,
                wasCorrect: attempt.wasCorrect,
                timestamp: attempt.timestamp,
                startingSRSStage: acceptedReview.data.startingSRSStage,
                endingSRSStage: acceptedReview.data.endingSRSStage
            )
        }
        guard matchedAttempt else {
            throw HermeticFixtureReviewLifecycleContractError
                .acceptedFinalizationSessionMismatch
        }
        return ReviewSessionSnapshot(
            version: recoverySession.version,
            state: "ready",
            stateMessage: nil,
            phase: recoverySession.phase,
            queuePolicy: recoverySession.queuePolicy,
            currentItem: recoverySession.currentItem,
            currentPromptSource: recoverySession.currentPromptSource,
            unseenQueue: recoverySession.unseenQueue,
            activeQueue: recoverySession.activeQueue,
            readyOrder: recoverySession.readyOrder,
            delayedOrder: recoverySession.delayedOrder,
            sessionItems: recoverySession.sessionItems,
            stepCount: recoverySession.stepCount,
            userAnswer: recoverySession.userAnswer,
            lastAnswerCorrect: recoverySession.lastAnswerCorrect,
            answerFeedbackHint: recoverySession.answerFeedbackHint,
            submissionError: nil,
            retryAvailableAt: nil,
            pendingCommitAssignmentID: nil,
            attemptHistory: projectedHistory,
            undo: nil,
            canUndo: false,
            isRetryingUndoPersistence: false,
            isWrapUpEnabled: recoverySession.isWrapUpEnabled,
            wrapUpRemainingCount: recoverySession.isWrapUpEnabled
                ? max(0, recoverySession.wrapUpRemainingCount - 1)
                : recoverySession.wrapUpRemainingCount,
            wrapUpAssignmentIDs: recoverySession.wrapUpAssignmentIDs,
            timerModeEnabled: recoverySession.timerModeEnabled,
            pendingHalfCompletionCount: recoverySession.pendingHalfCompletionCount,
            pronunciationRandomOffset: recoverySession.pronunciationRandomOffset,
            queueRandomState: recoverySession.queueRandomState,
            reviewPromptOrder: recoverySession.reviewPromptOrder,
            localResourceBundle: recoverySession.localResourceBundle,
            savedAt: recoverySession.savedAt
        )
    }

    /// Accepts the local-only lifecycle fields that a failed finalization may
    /// update while requiring the complete pending transaction identity to stay fixed.
    public static func validateAcceptedRecoveryEvolution(
        seed: HermeticFixtureReviewRecoveryState,
        current: HermeticFixtureReviewRecoveryState
    ) throws {
        try validateAcceptedRecoveryJournal(seed)
        try validateAcceptedRecoveryJournal(current)
        guard seed.pendingReviews == current.pendingReviews,
              seed.mutations == current.mutations,
              HermeticFixtureReviewAcceptedRecoverySessionBinding(seed.session)
                == HermeticFixtureReviewAcceptedRecoverySessionBinding(current.session) else {
            throw HermeticFixtureReviewLifecycleContractError
                .acceptedFinalizationJournalMismatch
        }
    }

    /// Validates fixture persistence after the fail-once transaction reached its
    /// durable terminal. The pending journal must be gone, and the session must
    /// be either the exact atomic finalization snapshot or the exact empty-queue
    /// completion snapshot that `ReviewSessionViewModel.next()` saves immediately
    /// afterward. Save time is observation context and is intentionally excluded.
    public static func validateAcceptedFinalizationCompletion(
        seed: HermeticFixtureReviewRecoveryState,
        current: HermeticFixtureReviewRecoveryState
    ) throws {
        try validateAcceptedRecoveryJournal(seed)
        guard current.pendingReviews.isEmpty,
              current.mutations.isEmpty,
              let assignmentID = seed.session.pendingCommitAssignmentID,
              let acceptedReview = seed.mutations[assignmentID]?.acceptedResult?.review else {
            throw HermeticFixtureReviewLifecycleContractError
                .acceptedFinalizationJournalMismatch
        }
        let atomicFinalSession = try makeExpectedFinalSession(
            from: seed.session,
            assignmentID: assignmentID,
            acceptedReview: acceptedReview
        )
        let completedSession = makeExpectedCompletedSession(from: atomicFinalSession)
        guard hermeticFixtureReviewSessionsMatchExceptSavedAt(
            current.session,
            atomicFinalSession
        ) || hermeticFixtureReviewSessionsMatchExceptSavedAt(
            current.session,
            completedSession
        ) else {
            throw HermeticFixtureReviewLifecycleContractError
                .acceptedFinalizationSessionMismatch
        }
    }

    private static func makeExpectedCompletedSession(
        from atomicFinalSession: ReviewSessionSnapshot
    ) -> ReviewSessionSnapshot {
        ReviewSessionSnapshot(
            version: atomicFinalSession.version,
            state: "complete",
            stateMessage: nil,
            phase: atomicFinalSession.phase,
            queuePolicy: atomicFinalSession.queuePolicy,
            currentItem: nil,
            currentPromptSource: nil,
            unseenQueue: [],
            activeQueue: [],
            readyOrder: [],
            delayedOrder: [],
            sessionItems: atomicFinalSession.sessionItems,
            stepCount: atomicFinalSession.stepCount + 1,
            userAnswer: "",
            lastAnswerCorrect: nil,
            answerFeedbackHint: nil,
            submissionError: nil,
            retryAvailableAt: nil,
            pendingCommitAssignmentID: nil,
            attemptHistory: atomicFinalSession.attemptHistory,
            undo: nil,
            canUndo: false,
            isRetryingUndoPersistence: false,
            isWrapUpEnabled: false,
            wrapUpRemainingCount: 0,
            timerModeEnabled: false,
            pendingHalfCompletionCount: 0,
            pronunciationRandomOffset: atomicFinalSession.pronunciationRandomOffset,
            queueRandomState: atomicFinalSession.queueRandomState,
            reviewPromptOrder: atomicFinalSession.reviewPromptOrder,
            localResourceBundle: atomicFinalSession.localResourceBundle,
            savedAt: atomicFinalSession.savedAt
        )
    }

    private static func validateAcceptedRecoveryJournal(
        _ journal: HermeticFixtureReviewRecoveryState
    ) throws {
        switch HermeticFixtureReviewRecoveryValidator.actionGate(for: journal) {
        case .failClosed:
            throw HermeticFixtureReviewLifecycleContractError
                .acceptedFinalizationJournalMismatch
        case .permitted(let actions) where actions == [.finishOnDevice]:
            guard let assignmentID = journal.session.pendingCommitAssignmentID,
                  let pending = journal.pendingReviews[assignmentID],
                  journal.mutations[assignmentID] != nil else {
                throw HermeticFixtureReviewLifecycleContractError
                    .acceptedFinalizationJournalMismatch
            }
            do {
                try journal.session.validatePendingRecoveryIdentity(
                    assignmentID: assignmentID,
                    subjectID: pending.subjectID,
                    subjectType: pending.subjectType
                )
            } catch {
                throw HermeticFixtureReviewLifecycleContractError
                    .acceptedFinalizationJournalMismatch
            }
            do {
                let subjects = try journal.session.validatedLocalSubjects()
                guard subjects[pending.subjectID]?.object == pending.subjectType else {
                    throw HermeticFixtureReviewLifecycleContractError
                        .acceptedFinalizationJournalMismatch
                }
            } catch let error as HermeticFixtureReviewLifecycleContractError {
                throw error
            } catch {
                throw HermeticFixtureReviewLifecycleContractError
                    .acceptedFinalizationJournalMismatch
            }
        case .permitted:
            throw HermeticFixtureReviewLifecycleContractError
                .acceptedFinalizationNotAccepted
        }
    }
}

enum HermeticFixtureReviewAcceptedFinalizationTransition: Equatable, Sendable {
    case failed(attemptCount: Int)
    case persisted(attemptCount: Int)
    case alreadyPersisted(attemptCount: Int)
}

enum HermeticFixtureReviewLifecycleDurableBinding: Codable, Equatable, Sendable {
    case acceptedFinalization(HermeticFixtureReviewAcceptedFinalizationBinding)
}

/// Codable mirror of one pending row, including its dictionary key.
struct HermeticFixtureReviewPendingJournalRow: Codable, Equatable, Sendable {
    let key: Int
    let assignmentID: Int
    let subjectID: Int
    let subjectType: String
    let hasReadings: Bool
    let meaningCompleted: Bool
    let readingCompleted: Bool
    let incorrectMeaningAnswers: Int
    let incorrectReadingAnswers: Int
    let updatedAt: Date
    let originalAvailableAt: Date?
    let originalSRSStage: Int?

    init(key: Int, snapshot: PendingReviewSnapshot) {
        self.key = key
        assignmentID = snapshot.assignmentID
        subjectID = snapshot.subjectID
        subjectType = snapshot.subjectType
        hasReadings = snapshot.hasReadings
        meaningCompleted = snapshot.meaningCompleted
        readingCompleted = snapshot.readingCompleted
        incorrectMeaningAnswers = snapshot.incorrectMeaningAnswers
        incorrectReadingAnswers = snapshot.incorrectReadingAnswers
        updatedAt = snapshot.updatedAt
        originalAvailableAt = snapshot.originalAvailableAt
        originalSRSStage = snapshot.originalSRSStage
    }

    var snapshot: PendingReviewSnapshot {
        PendingReviewSnapshot(
            assignmentID: assignmentID,
            subjectID: subjectID,
            subjectType: subjectType,
            hasReadings: hasReadings,
            meaningCompleted: meaningCompleted,
            readingCompleted: readingCompleted,
            incorrectMeaningAnswers: incorrectMeaningAnswers,
            incorrectReadingAnswers: incorrectReadingAnswers,
            updatedAt: updatedAt,
            originalAvailableAt: originalAvailableAt,
            originalSRSStage: originalSRSStage
        )
    }
}

/// Stable identity of an accepted recovery session. Error copy, cooldown
/// presentation, and save time may advance after a failed local write; every
/// queue, subject, answer, and pending-transaction field remains bound.
fileprivate struct HermeticFixtureReviewAcceptedRecoverySessionBinding:
    Codable, Equatable, Sendable
{
    let version: Int
    let state: String
    let phase: String
    let queuePolicy: String
    let currentItem: ReviewSessionQueueEntrySnapshot?
    let currentPromptSource: String?
    let unseenQueue: [ReviewSessionQueueEntrySnapshot]
    let activeQueue: [ReviewSessionQueueEntrySnapshot]
    let readyOrder: [ReviewSessionPromptKeySnapshot]
    let delayedOrder: [ReviewSessionPromptKeySnapshot]?
    let sessionItems: [ReviewSessionProgressSnapshot]
    let stepCount: Int
    let userAnswer: String
    let lastAnswerCorrect: Bool?
    let answerFeedbackHint: String?
    let pendingCommitAssignmentID: Int?
    let attemptHistory: [ReviewAttemptSnapshot]
    let undo: ReviewSessionUndoSnapshot?
    let canUndo: Bool
    let isRetryingUndoPersistence: Bool
    let isWrapUpEnabled: Bool
    let wrapUpRemainingCount: Int
    let wrapUpAssignmentIDs: [Int]?
    let timerModeEnabled: Bool
    let pendingHalfCompletionCount: Int
    let pronunciationRandomOffset: Int
    let queueRandomState: UInt64?
    let reviewPromptOrder: ReviewPromptOrder?
    let localResourceBundle: ReviewSessionLocalResourceBundle?

    init(_ snapshot: ReviewSessionSnapshot) {
        version = snapshot.version
        state = snapshot.state
        phase = snapshot.phase
        queuePolicy = snapshot.queuePolicy
        currentItem = snapshot.currentItem
        currentPromptSource = snapshot.currentPromptSource
        unseenQueue = snapshot.unseenQueue
        activeQueue = snapshot.activeQueue
        readyOrder = snapshot.readyOrder
        delayedOrder = snapshot.delayedOrder
        sessionItems = snapshot.sessionItems
        stepCount = snapshot.stepCount
        userAnswer = snapshot.userAnswer
        lastAnswerCorrect = snapshot.lastAnswerCorrect
        answerFeedbackHint = snapshot.answerFeedbackHint
        pendingCommitAssignmentID = snapshot.pendingCommitAssignmentID
        attemptHistory = snapshot.attemptHistory
        undo = snapshot.undo
        canUndo = snapshot.canUndo
        isRetryingUndoPersistence = snapshot.isRetryingUndoPersistence
        isWrapUpEnabled = snapshot.isWrapUpEnabled
        wrapUpRemainingCount = snapshot.wrapUpRemainingCount
        wrapUpAssignmentIDs = snapshot.wrapUpAssignmentIDs
        timerModeEnabled = snapshot.timerModeEnabled
        pendingHalfCompletionCount = snapshot.pendingHalfCompletionCount
        pronunciationRandomOffset = snapshot.pronunciationRandomOffset
        queueRandomState = snapshot.queueRandomState
        reviewPromptOrder = snapshot.reviewPromptOrder
        localResourceBundle = snapshot.localResourceBundle
    }
}

/// Exact Codable identity of the complete atomic local-finalization transaction.
struct HermeticFixtureReviewAcceptedFinalizationBinding:
    Codable, Equatable, Sendable
{
    struct MutationRow: Codable, Equatable, Sendable {
        let key: Int
        let snapshot: ReviewMutationSnapshot
    }

    let pendingRows: [HermeticFixtureReviewPendingJournalRow]
    let mutationRows: [MutationRow]
    let recoverySession: ReviewSessionSnapshot
    fileprivate let stableRecoverySession: HermeticFixtureReviewAcceptedRecoverySessionBinding
    let finalSession: ReviewSessionSnapshot

    init(request: HermeticFixtureReviewAcceptedFinalizationRequest) {
        let journal = request.journal
        pendingRows = journal.pendingReviews
            .map { HermeticFixtureReviewPendingJournalRow(key: $0.key, snapshot: $0.value) }
            .sorted { $0.key < $1.key }
        mutationRows = journal.mutations
            .map { MutationRow(key: $0.key, snapshot: $0.value) }
            .sorted { $0.key < $1.key }
        recoverySession = journal.session
        stableRecoverySession = HermeticFixtureReviewAcceptedRecoverySessionBinding(journal.session)
        finalSession = request.finalSession
    }

    static func == (
        lhs: HermeticFixtureReviewAcceptedFinalizationBinding,
        rhs: HermeticFixtureReviewAcceptedFinalizationBinding
    ) -> Bool {
        lhs.pendingRows == rhs.pendingRows
            && lhs.mutationRows == rhs.mutationRows
            && lhs.stableRecoverySession == rhs.stableRecoverySession
            && hermeticFixtureReviewSessionsMatchExceptSavedAt(
                lhs.finalSession,
                rhs.finalSession
            )
    }

    func journal(referenceDate: Date) -> HermeticFixtureReviewRecoveryState {
        HermeticFixtureReviewRecoveryState(
            referenceDate: referenceDate,
            pendingReviews: Dictionary(
                uniqueKeysWithValues: pendingRows.map { ($0.key, $0.snapshot) }
            ),
            mutations: Dictionary(
                uniqueKeysWithValues: mutationRows.map { ($0.key, $0.snapshot) }
            ),
            session: recoverySession
        )
    }
}

private func hermeticFixtureReviewSessionsMatchExceptSavedAt(
    _ lhs: ReviewSessionSnapshot,
    _ rhs: ReviewSessionSnapshot
) -> Bool {
    lhs.version == rhs.version
        && lhs.state == rhs.state
        && lhs.stateMessage == rhs.stateMessage
        && lhs.phase == rhs.phase
        && lhs.queuePolicy == rhs.queuePolicy
        && lhs.currentItem == rhs.currentItem
        && lhs.currentPromptSource == rhs.currentPromptSource
        && lhs.unseenQueue == rhs.unseenQueue
        && lhs.activeQueue == rhs.activeQueue
        && lhs.readyOrder == rhs.readyOrder
        && lhs.delayedOrder == rhs.delayedOrder
        && lhs.sessionItems == rhs.sessionItems
        && lhs.stepCount == rhs.stepCount
        && lhs.userAnswer == rhs.userAnswer
        && lhs.lastAnswerCorrect == rhs.lastAnswerCorrect
        && lhs.answerFeedbackHint == rhs.answerFeedbackHint
        && lhs.submissionError == rhs.submissionError
        && lhs.retryAvailableAt == rhs.retryAvailableAt
        && lhs.pendingCommitAssignmentID == rhs.pendingCommitAssignmentID
        && lhs.attemptHistory == rhs.attemptHistory
        && lhs.undo == rhs.undo
        && lhs.canUndo == rhs.canUndo
        && lhs.isRetryingUndoPersistence == rhs.isRetryingUndoPersistence
        && lhs.isWrapUpEnabled == rhs.isWrapUpEnabled
        && lhs.wrapUpRemainingCount == rhs.wrapUpRemainingCount
        && lhs.timerModeEnabled == rhs.timerModeEnabled
        && lhs.pendingHalfCompletionCount == rhs.pendingHalfCompletionCount
        && lhs.pronunciationRandomOffset == rhs.pronunciationRandomOffset
        && lhs.queueRandomState == rhs.queueRandomState
        && lhs.reviewPromptOrder == rhs.reviewPromptOrder
        && lhs.localResourceBundle == rhs.localResourceBundle
}

/// Dedicated run-and-account state for Review lifecycle scripts.
///
/// This store can be constructed only from the fixture-process capability. It neither shares
/// production defaults nor accepts caller-authored storage keys.
actor HermeticFixtureReviewLifecycleStateStore {
    private struct Entry: Codable, Equatable {
        let script: HermeticFixtureReviewLifecycleScript
        var attemptCount: Int
        let binding: HermeticFixtureReviewLifecycleDurableBinding
    }

    private struct Envelope: Codable, Equatable {
        let version: Int
        let scope: FixtureAccountScope
        var entries: [Entry]
    }

    private static let version = 3
    private static let storageCoordination = HermeticFixtureStorageCriticalSection.shared

    private let defaults: UserDefaults
    private let scope: FixtureAccountScope
    private let storageKey: String
    private let legacyV2StorageKey: String
    private let corruptionMarkerKey: String

    init(capability: HermeticFixtureScriptStorageCapability) {
        defaults = capability.defaults
        scope = capability.scope
        storageKey = "WaniKani.Fixtures.ReviewLifecycle.v3.\(capability.scope.storagePartition)"
        legacyV2StorageKey =
            "WaniKani.Fixtures.ReviewLifecycle.v2.\(capability.scope.storagePartition)"
        corruptionMarkerKey = "\(storageKey).corrupt"
    }

    func advanceAcceptedFinalization(
        _ script: HermeticFixtureReviewLifecycleScript,
        binding: HermeticFixtureReviewLifecycleDurableBinding
    ) throws -> HermeticFixtureReviewAcceptedFinalizationTransition {
        try Task.checkCancellation()
        return try Self.storageCoordination.sync {
            try Task.checkCancellation()
            var envelope = try loadEnvelope()
            if let index = envelope.entries.firstIndex(where: { $0.script == script }) {
                guard envelope.entries[index].binding == binding else {
                    throw HermeticFixtureReviewLifecycleContractError.durableBindingMismatch
                }
                switch envelope.entries[index].attemptCount {
                case 1:
                    envelope.entries[index].attemptCount = 2
                    try Task.checkCancellation()
                    try persist(envelope)
                    return .persisted(attemptCount: 2)
                case 2:
                    return .alreadyPersisted(attemptCount: 2)
                default:
                    markCorrupt()
                    throw HermeticFixtureScriptContractError.corruptRunState
                }
            }
            envelope.entries.append(Entry(
                script: script,
                attemptCount: 1,
                binding: binding
            ))
            try Task.checkCancellation()
            try persist(envelope)
            return .failed(attemptCount: 1)
        }
    }

    func attemptCount(for script: HermeticFixtureReviewLifecycleScript) throws -> Int {
        try Self.storageCoordination.sync {
            try loadEnvelope().entries.first(where: { $0.script == script })?.attemptCount ?? 0
        }
    }

    func resetRunScopedState() {
        Self.storageCoordination.sync {
            defaults.removeObject(forKey: storageKey)
            defaults.removeObject(forKey: corruptionMarkerKey)
            defaults.removeObject(forKey: legacyV2StorageKey)
        }
    }

#if DEBUG
    /// Seeds a decodable but unvalidated envelope for durable fail-closed tests only.
    func persistUnvalidatedAcceptedFinalizationForTesting(
        _ request: HermeticFixtureReviewAcceptedFinalizationRequest
    ) throws {
        try Self.storageCoordination.sync {
            try persist(Envelope(
                version: Self.version,
                scope: scope,
                entries: [Entry(
                    script: .acceptedFinalizationWriteFailsOnce,
                    attemptCount: 1,
                    binding: .acceptedFinalization(
                        HermeticFixtureReviewAcceptedFinalizationBinding(request: request)
                    )
                )]
            ))
        }
    }

    /// Seeds the retired v2 key so compatibility tests can prove it fails closed.
    func persistLegacyV2StateForTesting(_ data: Data) {
        Self.storageCoordination.sync {
            defaults.set(data, forKey: legacyV2StorageKey)
        }
    }
#endif

    private func loadEnvelope() throws -> Envelope {
        guard defaults.object(forKey: corruptionMarkerKey) == nil else {
            throw HermeticFixtureScriptContractError.corruptRunState
        }
        guard defaults.object(forKey: legacyV2StorageKey) == nil else {
            markCorrupt()
            defaults.removeObject(forKey: legacyV2StorageKey)
            throw HermeticFixtureScriptContractError.corruptRunState
        }
        guard let stored = defaults.object(forKey: storageKey) else {
            return Envelope(version: Self.version, scope: scope, entries: [])
        }
        guard let data = stored as? Data,
              let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
              envelope.version == Self.version,
              envelope.scope == scope,
              Set(envelope.entries.map(\.script)).count == envelope.entries.count,
              envelope.entries.allSatisfy(Self.isValid) else {
            markCorrupt()
            throw HermeticFixtureScriptContractError.corruptRunState
        }
        return envelope
    }

    private func persist(_ envelope: Envelope) throws {
        guard let data = try? JSONEncoder().encode(envelope) else {
            markCorrupt()
            throw HermeticFixtureScriptContractError.corruptRunState
        }
        defaults.set(data, forKey: storageKey)
    }

    private func markCorrupt() {
        defaults.set(true, forKey: corruptionMarkerKey)
        defaults.removeObject(forKey: storageKey)
    }

    private static func isValid(_ entry: Entry) -> Bool {
        switch entry.script {
        case .acceptedFinalizationWriteFailsOnce:
            guard case .acceptedFinalization(let binding) = entry.binding,
                  Set(binding.pendingRows.map(\.key)).count == binding.pendingRows.count,
                  Set(binding.mutationRows.map(\.key)).count == binding.mutationRows.count,
                  binding.stableRecoverySession
                    == HermeticFixtureReviewAcceptedRecoverySessionBinding(
                        binding.recoverySession
                    ),
                  (1...2).contains(entry.attemptCount) else { return false }
            do {
                try HermeticFixtureReviewLifecycleRequestValidator.validateAcceptedFinalization(
                    HermeticFixtureReviewAcceptedFinalizationRequest(
                        journal: binding.journal(referenceDate: binding.recoverySession.savedAt),
                        finalSession: binding.finalSession
                    )
                )
                return true
            } catch {
                return false
            }
        case .generationTransitionRequiresExactBinding:
            return false
        }
    }
}

/// Validates the entire Review mutation journal before deriving any recovery action.
///
/// A valid accepted pair may finish locally even while a network cooldown is active.
/// Any orphan or mismatched row blocks every action, including that local finalization.
public enum HermeticFixtureReviewRecoveryValidator {
    public static func actionGate(
        for state: HermeticFixtureReviewRecoveryState
    ) -> HermeticFixtureReviewRecoveryActionGate {
        guard state.session.version == ReviewSessionSnapshot.currentVersion else {
            return .failClosed(.invalidJournal(
                assignmentID: state.session.pendingCommitAssignmentID
            ))
        }

        let pendingAssignmentIDs = Set(state.pendingReviews.keys)
        let mutationAssignmentIDs = Set(state.mutations.keys)
        guard pendingAssignmentIDs == mutationAssignmentIDs else {
            let unmatchedAssignmentID = pendingAssignmentIDs
                .symmetricDifference(mutationAssignmentIDs)
                .min()
            return .failClosed(.invalidJournal(assignmentID: unmatchedAssignmentID))
        }

        let orderedMutations = state.mutations.sorted { lhs, rhs in
            if lhs.value.payload.createdAt == rhs.value.payload.createdAt {
                return lhs.key < rhs.key
            }
            return lhs.value.payload.createdAt < rhs.value.payload.createdAt
        }
        for (assignmentID, mutation) in orderedMutations {
            guard assignmentID == mutation.payload.assignmentID,
                  mutation.version == ReviewMutationSnapshot.currentVersion,
                  let pending = state.pendingReviews[assignmentID],
                  pendingMatchesMutation(pending, mutation),
                  acceptedResultIsValid(mutation) else {
                return .failClosed(.invalidJournal(assignmentID: assignmentID))
            }
        }

        guard let visibleAssignmentID = state.session.pendingCommitAssignmentID,
              let visiblePending = state.pendingReviews[visibleAssignmentID],
              let visibleMutation = state.mutations[visibleAssignmentID],
              pendingMatchesMutation(visiblePending, visibleMutation),
              acceptedResultIsValid(visibleMutation) else {
            return .failClosed(.invalidJournal(
                assignmentID: state.session.pendingCommitAssignmentID
            ))
        }

        switch visibleMutation.phase {
        case .accepted:
            return .permitted([.finishOnDevice])
        case .prepared:
            guard cooldownHasElapsed(in: state) else { return .permitted([]) }
            return .permitted([.submitReview])
        case .retryable:
            guard cooldownHasElapsed(in: state) else { return .permitted([]) }
            return .permitted([.retrySubmission])
        case .reconciliationRequired:
            guard cooldownHasElapsed(in: state) else { return .permitted([]) }
            return .permitted([.checkStatus])
        }
    }

    private static func cooldownHasElapsed(
        in state: HermeticFixtureReviewRecoveryState
    ) -> Bool {
        guard let retryAvailableAt = state.session.retryAvailableAt else { return true }
        return retryAvailableAt <= state.referenceDate
    }

    private static func pendingMatchesMutation(
        _ pending: PendingReviewSnapshot,
        _ mutation: ReviewMutationSnapshot
    ) -> Bool {
        pending.assignmentID == mutation.payload.assignmentID &&
            pending.subjectID == mutation.payload.subjectID &&
            pending.subjectType == mutation.payload.subjectType &&
            pending.incorrectMeaningAnswers == mutation.payload.incorrectMeaningAnswers &&
            pending.incorrectReadingAnswers == mutation.payload.incorrectReadingAnswers &&
            pending.updatedAt == mutation.payload.createdAt &&
            pending.isComplete
    }

    private static func acceptedResultIsValid(
        _ mutation: ReviewMutationSnapshot
    ) -> Bool {
        switch mutation.phase {
        case .accepted:
            guard let acceptedResult = mutation.acceptedResult else { return false }
            return acceptedResult.isCoherent(with: mutation.payload)
        case .prepared, .retryable, .reconciliationRequired:
            return mutation.acceptedResult == nil
        }
    }
}

extension HermeticFixtureReviewRecoveryScript {
    /// Builds only fixed local values. It performs no clock, storage, authentication,
    /// repository, singleton, Keychain, or transport access.
    func makeDeterministicState() -> HermeticFixtureReviewRecoveryState {
        switch self {
        case .acceptedCooldownPairWithOrphanJournal:
            let referenceDate = Date(timeIntervalSince1970: 2_000_000_000)
            let acceptedAssignmentID = 41_214
            let orphanAssignmentID = 41_215
            let subjectID = 51_214
            let completedAt = referenceDate.addingTimeInterval(-10)
            let cooldownDeadline = referenceDate.addingTimeInterval(30)

            let pending = PendingReviewSnapshot(
                assignmentID: acceptedAssignmentID,
                subjectID: subjectID,
                subjectType: SubjectType.kanji.rawValue,
                hasReadings: true,
                meaningCompleted: true,
                readingCompleted: true,
                incorrectMeaningAnswers: 1,
                incorrectReadingAnswers: 0,
                updatedAt: completedAt
            )
            let acceptedPayload = ReviewMutationPayload(
                assignmentID: pending.assignmentID,
                subjectID: pending.subjectID,
                subjectType: pending.subjectType,
                incorrectMeaningAnswers: pending.incorrectMeaningAnswers,
                incorrectReadingAnswers: pending.incorrectReadingAnswers,
                createdAt: pending.updatedAt
            )
            let acceptedReview = Review(
                id: 61_214,
                object: "review",
                url: "fixture://reviews/61214",
                dataUpdatedAt: completedAt,
                data: ReviewData(
                    createdAt: acceptedPayload.createdAt,
                    assignmentID: acceptedPayload.assignmentID,
                    subjectID: acceptedPayload.subjectID,
                    spacedRepetitionSystemID: 1,
                    startingSRSStage: 1,
                    endingSRSStage: 2,
                    incorrectMeaningAnswers: acceptedPayload.incorrectMeaningAnswers,
                    incorrectReadingAnswers: acceptedPayload.incorrectReadingAnswers
                )
            )
            let acceptedMutation = ReviewMutationSnapshot(
                payload: acceptedPayload,
                phase: .accepted,
                acceptedResult: ReviewMutationAcceptedResult(
                    review: acceptedReview,
                    updatedAssignment: nil
                ),
                statusMessage: "WaniKani accepted this fixture review.",
                updatedAt: completedAt
            )
            let orphanMutation = ReviewMutationSnapshot(
                payload: ReviewMutationPayload(
                    assignmentID: orphanAssignmentID,
                    subjectID: subjectID,
                    subjectType: SubjectType.kanji.rawValue,
                    incorrectMeaningAnswers: 0,
                    incorrectReadingAnswers: 1,
                    createdAt: completedAt.addingTimeInterval(1)
                ),
                phase: .reconciliationRequired,
                statusMessage: "The fixture response was lost.",
                updatedAt: completedAt.addingTimeInterval(1)
            )
            let localSubject = SubjectSnapshot(
                id: subjectID,
                object: SubjectType.kanji.rawValue,
                characters: "習",
                slug: "fixture-review-kanji",
                level: 1,
                meanings: [
                    MeaningSnapshot(
                        meaning: "Practice",
                        primary: true,
                        acceptedAnswer: true
                    )
                ],
                readings: [
                    ReadingSnapshot(
                        reading: "しゅう",
                        primary: true,
                        acceptedAnswer: true,
                        type: "onyomi"
                    )
                ]
            )
            let session = ReviewSessionSnapshot(
                state: "pendingSubmission",
                stateMessage: "Finish this accepted fixture review on this device.",
                phase: "answering",
                queuePolicy: "normal",
                currentItem: nil,
                currentPromptSource: nil,
                unseenQueue: [],
                activeQueue: [],
                readyOrder: [],
                delayedOrder: [],
                sessionItems: [
                    ReviewSessionProgressSnapshot(
                        assignmentID: pending.assignmentID,
                        subjectID: pending.subjectID,
                        subjectType: pending.subjectType,
                        incorrectMeaningAnswers: pending.incorrectMeaningAnswers,
                        incorrectReadingAnswers: pending.incorrectReadingAnswers,
                        meaningCorrect: pending.meaningCompleted,
                        readingCorrect: pending.readingCompleted,
                        hasReadings: pending.hasReadings,
                        pendingUpdatedAt: pending.updatedAt
                    )
                ],
                stepCount: 0,
                userAnswer: "",
                lastAnswerCorrect: nil,
                answerFeedbackHint: nil,
                submissionError: "WaniKani accepted this fixture review.",
                retryAvailableAt: cooldownDeadline,
                pendingCommitAssignmentID: acceptedAssignmentID,
                attemptHistory: [
                    ReviewAttemptSnapshot(
                        id: UUID(uuid: (
                            0x12, 0x80, 0x00, 0x00, 0x00, 0x00, 0x40, 0x00,
                            0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01
                        )),
                        assignmentID: acceptedAssignmentID,
                        subjectID: subjectID,
                        characters: "習",
                        subjectMeaning: "Practice",
                        questionType: "Reading",
                        userAnswer: "しゅう",
                        wasCorrect: true,
                        timestamp: completedAt,
                        startingSRSStage: nil,
                        endingSRSStage: nil
                    )
                ],
                undo: nil,
                canUndo: false,
                isRetryingUndoPersistence: false,
                isWrapUpEnabled: false,
                wrapUpRemainingCount: 0,
                timerModeEnabled: false,
                pendingHalfCompletionCount: 0,
                pronunciationRandomOffset: 0,
                localResourceBundle: ReviewSessionLocalResourceBundle(
                    subjects: [localSubject]
                ),
                savedAt: completedAt
            )
            return HermeticFixtureReviewRecoveryState(
                referenceDate: referenceDate,
                pendingReviews: [acceptedAssignmentID: pending],
                mutations: [
                    acceptedAssignmentID: acceptedMutation,
                    orphanAssignmentID: orphanMutation
                ],
                session: session
            )
        }
    }
}
