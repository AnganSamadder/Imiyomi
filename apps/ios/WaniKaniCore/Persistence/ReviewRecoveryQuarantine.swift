import Foundation

public enum ReviewRecoveryQuarantineError: LocalizedError, Equatable, Sendable {
    case unsupported
    case invalidRequest(String)
    case evidenceChanged
    case protectedWork(Int)
    case unsupportedArchiveVersion(Int)

    public var errorDescription: String? {
        switch self {
        case .unsupported:
            "This Review repository does not support archiving stale work."
        case .invalidRequest(let reason):
            "The stale Review archive request is invalid: \(reason)."
        case .evidenceChanged:
            "Saved Review work changed. Reload it before archiving."
        case .protectedWork(let assignmentID):
            "Review \(assignmentID) needs its existing recovery action before it can be archived."
        case .unsupportedArchiveVersion(let version):
            "Review archive version \(version) is not supported."
        }
    }
}

/// Observed replacement identity is evidence only; archiving never rebases old answers onto it.
public struct ReviewRecoveryIntervalIdentity: Codable, Hashable, Sendable {
    public let assignmentID: Int
    public let subjectID: Int
    public let subjectType: String
    public let availableAt: Date?
    public let srsStage: Int

    public init(assignmentID: Int, subjectID: Int, subjectType: String, availableAt: Date?, srsStage: Int) {
        self.assignmentID = assignmentID
        self.subjectID = subjectID
        self.subjectType = subjectType
        self.availableAt = availableAt
        self.srsStage = srsStage
    }
}

public struct ReviewRecoveryQuarantineSelection: Codable, Hashable, Sendable {
    public let assignmentID: Int
    public let observedReplacement: ReviewRecoveryIntervalIdentity?

    public init(assignmentID: Int, observedReplacement: ReviewRecoveryIntervalIdentity?) {
        self.assignmentID = assignmentID
        self.observedReplacement = observedReplacement
    }
}

/// Immutable compare-and-swap request. Expected collections describe the entire live store,
/// not just selected rows, so concurrent answers cannot be overwritten by a stale successor.
public struct ReviewRecoveryQuarantineRequest: Sendable {
    public let expectedSession: ReviewSessionSnapshot?
    public let expectedPendingReviews: [PendingReviewSnapshot]
    public let expectedMutations: [ReviewMutationSnapshot]
    public let expectedActiveQueue: [ActiveQueueItemSnapshot]
    public let selections: [ReviewRecoveryQuarantineSelection]
    public let reason: String
    public let quarantinedAt: Date
    public let successorSession: ReviewSessionSnapshot?

    public var selectedAssignmentIDs: Set<Int> { Set(selections.map(\.assignmentID)) }

    /// Preserve a compatible local completion's transport proof before resetting Undo.
    /// This is derived from the original evidence, never supplied by a caller.
    public var retainedPretransportMutation: ReviewMutationSnapshot? {
        guard let session = expectedSession,
              let pending = retainedCompletionWithoutJournal else { return nil }
        do {
            try session.validateLocalFeedbackRecovery(pending: pending, mutations: expectedMutations)
        } catch { return nil }
        return .prepared(ReviewMutationPayload(
            assignmentID: pending.assignmentID, subjectID: pending.subjectID, subjectType: pending.subjectType,
            incorrectMeaningAnswers: pending.incorrectMeaningAnswers,
            incorrectReadingAnswers: pending.incorrectReadingAnswers, createdAt: pending.updatedAt
        ), updatedAt: quarantinedAt)
    }

    private var retainedCompletionWithoutJournal: PendingReviewSnapshot? {
        guard let session = expectedSession,
              let id = session.pendingCommitAssignmentID ?? session.currentItem?.assignmentID,
              !selectedAssignmentIDs.contains(id),
              !expectedMutations.contains(where: { $0.payload.assignmentID == id }) else { return nil }
        return expectedPendingReviews.first { $0.assignmentID == id && $0.isComplete }
    }

    public init(
        expectedSession: ReviewSessionSnapshot?,
        expectedPendingReviews: [PendingReviewSnapshot],
        expectedMutations: [ReviewMutationSnapshot],
        expectedActiveQueue: [ActiveQueueItemSnapshot],
        selections: [ReviewRecoveryQuarantineSelection],
        reason: String,
        quarantinedAt: Date,
        successorSession: ReviewSessionSnapshot?
    ) throws {
        self.expectedSession = expectedSession
        self.expectedPendingReviews = expectedPendingReviews
        self.expectedMutations = expectedMutations
        self.expectedActiveQueue = expectedActiveQueue
        self.selections = selections
        self.reason = reason
        self.quarantinedAt = quarantinedAt
        self.successorSession = successorSession
        try validate()
    }

    private func validate() throws {
        let selected = selectedAssignmentIDs
        guard !selected.isEmpty, selected.count == selections.count,
              selected.allSatisfy({ $0 > 0 }),
              !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              Set(expectedPendingReviews.map(\.assignmentID)).count == expectedPendingReviews.count,
              Set(expectedMutations.map { $0.payload.assignmentID }).count == expectedMutations.count,
              Set(expectedActiveQueue.map {
                  ReviewSessionPromptKeySnapshot(assignmentID: $0.assignmentID, questionType: $0.questionType)
              }).count == expectedActiveQueue.count else {
            throw ReviewRecoveryQuarantineError.invalidRequest("empty or duplicate evidence")
        }
        try validateSelections(selected)
        try validateProtectedWork(selected)
        try validateSuccessor(selected)
        if let pending = retainedCompletionWithoutJournal, retainedPretransportMutation == nil {
            throw ReviewRecoveryQuarantineError.protectedWork(pending.assignmentID)
        }
    }

    private func validateSelections(_ selected: Set<Int>) throws {
        for selection in selections {
            if let replacement = selection.observedReplacement,
               replacement.assignmentID != selection.assignmentID {
                throw ReviewRecoveryQuarantineError.invalidRequest("replacement assignment differs")
            }
        }
        var known = Set(expectedPendingReviews.map(\.assignmentID))
        known.formUnion(expectedMutations.map { $0.payload.assignmentID })
        known.formUnion(expectedActiveQueue.map(\.assignmentID))
        if let session = expectedSession {
            guard ReviewSessionSnapshot.isKnownVersion(session.version) else {
                throw ReviewRecoveryQuarantineError.invalidRequest("unsupported active session")
            }
            known.formUnion(session.unseenQueue.map(\.assignmentID))
            known.formUnion(session.activeQueue.map(\.assignmentID))
            known.formUnion(session.sessionItems.map(\.assignmentID))
            if let current = session.currentItem { known.insert(current.assignmentID) }
            if let pending = session.pendingCommitAssignmentID { known.insert(pending) }
        }
        guard selected.isSubset(of: known) else {
            throw ReviewRecoveryQuarantineError.invalidRequest("selected assignment has no live evidence")
        }
    }

    private func validateProtectedWork(_ selected: Set<Int>) throws {
        for mutation in expectedMutations where selected.contains(mutation.payload.assignmentID) {
            guard mutation.version == ReviewMutationSnapshot.currentVersion,
                  mutation.phase == .prepared || mutation.phase == .retryable,
                  mutation.acceptedResult == nil else {
                throw ReviewRecoveryQuarantineError.protectedWork(mutation.payload.assignmentID)
            }
            if let pending = expectedPendingReviews.first(where: { $0.assignmentID == mutation.payload.assignmentID }) {
                guard pending.isComplete,
                      pending.subjectID == mutation.payload.subjectID,
                      pending.subjectType == mutation.payload.subjectType,
                      pending.incorrectMeaningAnswers == mutation.payload.incorrectMeaningAnswers,
                      pending.incorrectReadingAnswers == mutation.payload.incorrectReadingAnswers,
                      pending.updatedAt == mutation.payload.createdAt else {
                    throw ReviewRecoveryQuarantineError.invalidRequest("pending and mutation differ")
                }
            }
        }
        for pending in expectedPendingReviews where selected.contains(pending.assignmentID) && pending.isComplete {
            if !expectedMutations.contains(where: { $0.payload.assignmentID == pending.assignmentID }) {
                guard let session = expectedSession else {
                    throw ReviewRecoveryQuarantineError.protectedWork(pending.assignmentID)
                }
                do {
                    try session.validateLocalFeedbackRecovery(pending: pending, mutations: expectedMutations)
                } catch { throw ReviewRecoveryQuarantineError.protectedWork(pending.assignmentID) }
            }
        }
        if let pendingCommit = expectedSession?.pendingCommitAssignmentID,
           selected.contains(pendingCommit),
           !expectedMutations.contains(where: { $0.payload.assignmentID == pendingCommit }),
           !expectedPendingReviews.contains(where: { $0.assignmentID == pendingCommit && $0.isComplete }) {
            throw ReviewRecoveryQuarantineError.protectedWork(pendingCommit)
        }
    }

    private func validateSuccessor(_ selected: Set<Int>) throws {
        if let expectedSession {
            // Preserve history/resources and unrelated feedback even when the queue becomes empty.
            let expected = Self.successor(
                from: expectedSession, removing: selected,
                pendingReviews: expectedPendingReviews, savedAt: quarantinedAt
            )
            guard successorSession == expected else {
                throw ReviewRecoveryQuarantineError.invalidRequest("successor does not preserve unaffected work")
            }
        } else if successorSession != nil {
            throw ReviewRecoveryQuarantineError.invalidRequest("successor has no original session")
        }
    }

    /// Shared by storage and in-memory adapters. Ordering of fetched rows is not evidence.
    public func validateDurableEvidence(
        session: ReviewSessionSnapshot?,
        pendingReviews: [PendingReviewSnapshot],
        mutations: [ReviewMutationSnapshot],
        activeQueue: [ActiveQueueItemSnapshot]
    ) throws {
        guard session == expectedSession,
              pendingReviews.count == expectedPendingReviews.count,
              Set(pendingReviews) == Set(expectedPendingReviews),
              activeQueue.count == expectedActiveQueue.count,
              Set(activeQueue) == Set(expectedActiveQueue),
              mutations.count == expectedMutations.count,
              mutations.allSatisfy({ expectedMutations.contains($0) }) else {
            throw ReviewRecoveryQuarantineError.evidenceChanged
        }
    }

    /// Filters only explicitly selected stale assignments. No scheduler runs here.
    public static func successor(
        from session: ReviewSessionSnapshot,
        removing assignmentIDs: Set<Int>,
        pendingReviews: [PendingReviewSnapshot],
        savedAt: Date
    ) -> ReviewSessionSnapshot {
        let staleCurrent = session.currentItem.map { assignmentIDs.contains($0.assignmentID) } ?? false
        let retainedPending = pendingReviews.filter { !assignmentIDs.contains($0.assignmentID) }
        let pendingCommit = session.pendingCommitAssignmentID.flatMap { assignmentIDs.contains($0) ? nil : $0 }
        let wrapIDs = session.wrapUpAssignmentIDs.map { $0.filter { !assignmentIDs.contains($0) } }
        let outstanding = Set(session.unseenQueue.map(\.assignmentID) + session.activeQueue.map(\.assignmentID))
            .union(session.currentItem.map { [$0.assignmentID] } ?? [])
            .union(retainedPending.map(\.assignmentID))
            .union(session.sessionItems.filter {
                !$0.meaningCorrect || ($0.hasReadings && !$0.readingCorrect)
            }.map(\.assignmentID))
            .subtracting(assignmentIDs)
        let wrapRemaining = wrapIDs.map { Set($0).intersection(outstanding).count }
            ?? min(max(0, session.wrapUpRemainingCount), outstanding.count)
        let wrapEnabled = session.isWrapUpEnabled && wrapRemaining > 0
        return ReviewSessionSnapshot(
            version: session.version,
            state: staleCurrent ? "rebuildAfterQuarantine" : session.state,
            stateMessage: staleCurrent ? nil : session.stateMessage,
            phase: staleCurrent ? "answering" : session.phase,
            queuePolicy: session.queuePolicy,
            currentItem: staleCurrent ? nil : session.currentItem,
            currentPromptSource: staleCurrent ? nil : session.currentPromptSource,
            unseenQueue: session.unseenQueue.filter { !assignmentIDs.contains($0.assignmentID) },
            activeQueue: session.activeQueue.filter { !assignmentIDs.contains($0.assignmentID) },
            readyOrder: session.readyOrder.filter { !assignmentIDs.contains($0.assignmentID) },
            delayedOrder: session.delayedOrder?.filter { !assignmentIDs.contains($0.assignmentID) },
            sessionItems: session.sessionItems.filter { !assignmentIDs.contains($0.assignmentID) },
            stepCount: session.stepCount,
            userAnswer: staleCurrent ? "" : session.userAnswer,
            lastAnswerCorrect: staleCurrent ? nil : session.lastAnswerCorrect,
            answerFeedbackHint: staleCurrent ? nil : session.answerFeedbackHint,
            submissionError: staleCurrent ? nil : session.submissionError,
            retryAvailableAt: session.retryAvailableAt,
            pendingCommitAssignmentID: pendingCommit,
            attemptHistory: session.attemptHistory,
            undo: nil, canUndo: false, isRetryingUndoPersistence: false,
            isWrapUpEnabled: wrapEnabled,
            wrapUpRemainingCount: wrapEnabled ? wrapRemaining : 0,
            wrapUpAssignmentIDs: wrapEnabled ? wrapIDs : nil,
            timerModeEnabled: session.timerModeEnabled,
            pendingHalfCompletionCount: retainedPending.filter(\.isHalfComplete).count,
            pronunciationRandomOffset: session.pronunciationRandomOffset,
            queueRandomState: session.queueRandomState,
            localResourceBundle: session.localResourceBundle,
            savedAt: savedAt
        )
    }
}

/// Opaque original bytes: archive decoding does not decode or restore the active session.
public struct ReviewRecoverySessionEvidence: Codable, Equatable, Sendable {
    public let version: Int
    public let snapshotData: Data
    public let updatedAt: Date

    public init(version: Int, snapshotData: Data, updatedAt: Date) {
        self.version = version
        self.snapshotData = snapshotData
        self.updatedAt = updatedAt
    }
}

public struct ReviewRecoveryPendingEvidence: Codable, Equatable, Sendable {
    public let assignmentID: Int
    public let subjectID: Int
    public let subjectType: String
    public let hasReadings: Bool
    public let meaningCompleted: Bool
    public let readingCompleted: Bool
    public let incorrectMeaningAnswers: Int
    public let incorrectReadingAnswers: Int
    public let updatedAt: Date
    public let originalAvailableAt: Date?
    public let originalSRSStage: Int?

    public init(_ snapshot: PendingReviewSnapshot) {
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
}

public struct ReviewRecoveryMutationEvidence: Codable, Equatable, Sendable {
    public let assignmentID: Int
    public let version: Int
    public let payloadData: Data
    public let phase: String
    public let acceptedResultData: Data?
    public let statusMessage: String?
    public let retryAvailableAt: Date?
    public let updatedAt: Date

    public init(
        assignmentID: Int, version: Int, payloadData: Data, phase: String,
        acceptedResultData: Data?, statusMessage: String?, retryAvailableAt: Date?, updatedAt: Date
    ) {
        self.assignmentID = assignmentID
        self.version = version
        self.payloadData = payloadData
        self.phase = phase
        self.acceptedResultData = acceptedResultData
        self.statusMessage = statusMessage
        self.retryAvailableAt = retryAvailableAt
        self.updatedAt = updatedAt
    }
}

public struct ReviewRecoveryCompanionEvidence: Codable, Equatable, Sendable {
    public let id: String
    public let assignmentID: Int
    public let subjectID: Int
    public let subjectType: String
    public let questionType: String
    public let addedAt: Date

    public init(
        id: String, assignmentID: Int, subjectID: Int, subjectType: String, questionType: String, addedAt: Date
    ) {
        self.id = id
        self.assignmentID = assignmentID
        self.subjectID = subjectID
        self.subjectType = subjectType
        self.questionType = questionType
        self.addedAt = addedAt
    }
}

/// Read-only evidence envelope, deliberately independent of active session decoding.
/// There is no restore/submit API for this type.
public struct ReviewRecoveryQuarantine: Codable, Equatable, Identifiable, Sendable {
    public static let currentVersion = 1
    public let id: UUID
    public let version: Int
    public let quarantinedAt: Date
    public let reason: String
    public let selections: [ReviewRecoveryQuarantineSelection]
    public let originalSession: ReviewRecoverySessionEvidence?
    public let pendingReviews: [ReviewRecoveryPendingEvidence]
    public let mutations: [ReviewRecoveryMutationEvidence]
    public let companionQueue: [ReviewRecoveryCompanionEvidence]

    public init(
        id: UUID = UUID(), request: ReviewRecoveryQuarantineRequest,
        originalSession: ReviewRecoverySessionEvidence?,
        pendingReviews: [ReviewRecoveryPendingEvidence],
        mutations: [ReviewRecoveryMutationEvidence],
        companionQueue: [ReviewRecoveryCompanionEvidence]
    ) {
        self.id = id
        version = Self.currentVersion
        quarantinedAt = request.quarantinedAt
        reason = request.reason
        selections = request.selections
        self.originalSession = originalSession
        self.pendingReviews = pendingReviews
        self.mutations = mutations
        self.companionQueue = companionQueue
    }
}

public extension ReviewSessionSnapshot {
    /// Exact modern answer/Undo proof used before Next creates a transport journal.
    /// Existing journals keep their normal recovery paths; legacy or ambiguous work fails closed.
    func validateLocalFeedbackRecovery(
        pending: PendingReviewSnapshot,
        mutations: [ReviewMutationSnapshot]
    ) throws {
        guard version == Self.currentVersion, state == "ready", phase == "feedback",
              canUndo, lastAnswerCorrect == true, mutations.isEmpty,
              pending.isComplete, pendingCommitAssignmentID == pending.assignmentID,
              let current = currentItem, current.assignmentID == pending.assignmentID,
              ["Meaning", "Reading"].contains(current.questionType),
              let undo, undo.wasComplete,
              undo.previousSessionItem.assignmentID == pending.assignmentID,
              undo.previousPrompt.key == current.key, undo.restoredQueueItem.key == current.key,
              let attempt = attemptHistory.last, attempt.wasCorrect,
              attempt.assignmentID == pending.assignmentID, attempt.questionType == current.questionType,
              attempt.startingSRSStage == nil, attempt.endingSRSStage == nil,
              attempt.timestamp == pending.updatedAt,
              undo.previousAttemptCount == attemptHistory.count - 1,
              pending.hasReadings == undo.previousSessionItem.hasReadings,
              pending.incorrectMeaningAnswers == undo.previousSessionItem.incorrectMeaningAnswers,
              pending.incorrectReadingAnswers == undo.previousSessionItem.incorrectReadingAnswers,
              pending.meaningCompleted ==
                (undo.previousSessionItem.meaningCorrect || current.questionType == "Meaning"),
              pending.readingCompleted ==
                (undo.previousSessionItem.readingCorrect || current.questionType == "Reading") else {
            throw ReviewMutationError.journalMismatch
        }
        try validatePendingRecoveryIdentity(
            assignmentID: pending.assignmentID, subjectID: pending.subjectID, subjectType: pending.subjectType
        )
    }
}
