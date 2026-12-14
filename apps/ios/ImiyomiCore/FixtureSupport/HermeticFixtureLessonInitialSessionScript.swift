import Foundation

/// A closed Lesson persistence script for the picker-to-study durability boundary.
public enum HermeticFixtureLessonInitialSessionScript:
    String, Codable, CaseIterable, Hashable, Sendable
{
    case initialSaveFailsOnce
    case successfulControl
}

/// The only Lesson session operation authorized by this bounded script family.
public enum HermeticFixtureLessonSessionPersistenceCapability:
    String, Codable, Hashable, Sendable
{
    case createInitialSession
    case replaceRestoredSession
}

/// Real Lesson domain snapshots for one deterministic picker selection.
public struct HermeticFixtureLessonInitialSessionState: Equatable, Sendable {
    public let queue: [LessonQueueItemSnapshot]
    public let session: LessonSessionSnapshot

    public init(
        queue: [LessonQueueItemSnapshot],
        session: LessonSessionSnapshot
    ) {
        self.queue = queue
        self.session = session
    }
}

/// A bounded outcome that lets a root adapter keep the picker fail closed.
public enum HermeticFixtureLessonInitialSessionTerminal: Equatable, Sendable {
    case initialSaveFailed
    case awaitingDurableConfirmation
    case durableConfirmationRequired
    case persisted
    case alreadyPersisted
}

/// Durable progress for one run/account/script partition.
public struct HermeticFixtureLessonInitialSessionConsumptionState: Equatable, Sendable {
    public let attemptCount: Int
    public let failureConsumed: Bool
    public let confirmationPending: Bool
    public let sessionPersisted: Bool
    public let logicalPersistenceCount: Int

    public init(
        attemptCount: Int,
        failureConsumed: Bool,
        confirmationPending: Bool,
        sessionPersisted: Bool,
        logicalPersistenceCount: Int
    ) {
        self.attemptCount = attemptCount
        self.failureConsumed = failureConsumed
        self.confirmationPending = confirmationPending
        self.sessionPersisted = sessionPersisted
        self.logicalPersistenceCount = logicalPersistenceCount
    }
}

/// The result of one local, transport-free initial-session persistence attempt.
public struct HermeticFixtureLessonInitialSessionExecutionResult: Equatable, Sendable {
    public let script: HermeticFixtureLessonInitialSessionScript
    public let state: HermeticFixtureLessonInitialSessionState
    public let terminal: HermeticFixtureLessonInitialSessionTerminal
    public let consumption: HermeticFixtureLessonInitialSessionConsumptionState
    public let contentVersion: Int

    public init(
        script: HermeticFixtureLessonInitialSessionScript,
        state: HermeticFixtureLessonInitialSessionState,
        terminal: HermeticFixtureLessonInitialSessionTerminal,
        consumption: HermeticFixtureLessonInitialSessionConsumptionState,
        contentVersion: Int
    ) {
        self.script = script
        self.state = state
        self.terminal = terminal
        self.consumption = consumption
        self.contentVersion = contentVersion
    }

    /// Picker dismissal is forbidden until the exact session is durable.
    public var permitsPickerDismissal: Bool {
        terminal == .persisted || terminal == .alreadyPersisted
    }

    /// Initial content must not outrun the durable session boundary.
    public var permitsInitialContentLoad: Bool {
        permitsPickerDismissal
    }

    /// The exact snapshot a fixture adapter must insert before acknowledging it.
    public var sessionToPersist: LessonSessionSnapshot? {
        terminal == .awaitingDurableConfirmation ? state.session : nil
    }

    /// The exact durable state, exposed only after post-insert confirmation.
    public var confirmedPersistedSession: LessonSessionSnapshot? {
        permitsPickerDismissal ? state.session : nil
    }

}

/// Validates the full picker queue/session identity before persistence is permitted.
public enum HermeticFixtureLessonInitialSessionValidator {
    public static func isCoherent(
        _ state: HermeticFixtureLessonInitialSessionState
    ) -> Bool {
        let queueAssignmentIDs = state.queue.map(\.assignmentID)
        guard !queueAssignmentIDs.isEmpty,
              Set(queueAssignmentIDs).count == queueAssignmentIDs.count,
              state.session.remainingAssignmentIDs == queueAssignmentIDs,
              state.session.totalAssignmentCount == queueAssignmentIDs.count,
              state.session.phase == .studying,
              state.session.questionType == .meaning,
              state.session.currentStudyAssignmentID == queueAssignmentIDs.first,
              state.session.quizPrompts == nil,
              state.session.draftAnswer == nil,
              state.session.pendingCompletionAssignmentID == nil,
              state.session.pendingCompletionStartedAt == nil,
              state.session.completionIntentState == nil,
              state.session.submissionErrorMessage == nil,
              state.session.gradedCorrectAnswer == nil,
              state.session.gradedIncorrectAnswer == nil else {
            return false
        }
        return Set(state.queue.map(\.subject.id)).count == state.queue.count
    }
}

extension HermeticFixtureLessonInitialSessionScript {
    static let contentVersion = 1

    /// Builds fixed local values without clock, auth, Keychain, repository,
    /// singleton, production persistence, or transport access.
    func makeDeterministicState() -> HermeticFixtureLessonInitialSessionState {
        let queue = [
            LessonQueueItemSnapshot(
                assignmentID: 71_101,
                subject: SubjectSnapshot(
                    id: 81_101,
                    object: SubjectType.radical.rawValue,
                    characters: "一",
                    slug: "fixture-line",
                    level: 1,
                    lessonPosition: 1,
                    meanings: [MeaningSnapshot(
                        meaning: "Line",
                        primary: true,
                        acceptedAnswer: true
                    )],
                    readings: [],
                    meaningMnemonic: "A fixed local line used only by the fixture."
                )
            ),
            LessonQueueItemSnapshot(
                assignmentID: 71_102,
                subject: SubjectSnapshot(
                    id: 81_102,
                    object: SubjectType.kanji.rawValue,
                    characters: "山",
                    slug: "fixture-mountain",
                    level: 1,
                    lessonPosition: 2,
                    meanings: [MeaningSnapshot(
                        meaning: "Mountain",
                        primary: true,
                        acceptedAnswer: true
                    )],
                    readings: [ReadingSnapshot(
                        reading: "さん",
                        primary: true,
                        acceptedAnswer: true,
                        type: "onyomi"
                    )],
                    meaningMnemonic: "A fixed local mountain used only by the fixture.",
                    readingMnemonic: "Read the fixed local mountain as さん."
                )
            ),
            LessonQueueItemSnapshot(
                assignmentID: 71_103,
                subject: SubjectSnapshot(
                    id: 81_103,
                    object: SubjectType.vocabulary.rawValue,
                    characters: "山",
                    slug: "fixture-mountain-vocabulary",
                    level: 1,
                    lessonPosition: 3,
                    meanings: [MeaningSnapshot(
                        meaning: "Mountain",
                        primary: true,
                        acceptedAnswer: true
                    )],
                    readings: [ReadingSnapshot(
                        reading: "やま",
                        primary: true,
                        acceptedAnswer: true
                    )],
                    meaningMnemonic: "A fixed local vocabulary item used only by the fixture.",
                    readingMnemonic: "Read the fixed local vocabulary as やま.",
                    partsOfSpeech: ["noun"]
                )
            )
        ]
        let session = LessonSessionSnapshot(
            remainingAssignmentIDs: queue.map(\.assignmentID),
            totalAssignmentCount: queue.count,
            phase: .studying,
            questionType: .meaning,
            currentStudyAssignmentID: queue.first?.assignmentID
        )
        return HermeticFixtureLessonInitialSessionState(queue: queue, session: session)
    }
}
