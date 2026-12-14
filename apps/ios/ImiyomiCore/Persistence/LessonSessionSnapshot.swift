import Foundation

/// Minimal persisted position for an interrupted native lesson batch.
public struct LessonQuizPromptSnapshot: Sendable, Codable, Hashable {
    public let assignmentID: Int
    public let questionType: LessonSessionSnapshot.QuestionType

    public init(assignmentID: Int, questionType: LessonSessionSnapshot.QuestionType) {
        self.assignmentID = assignmentID
        self.questionType = questionType
    }
}

/// A correct lesson-quiz result that is waiting for the learner to continue.
public struct LessonGradedCorrectAnswerSnapshot: Sendable, Codable, Hashable {
    public let assignmentID: Int
    public let questionType: LessonSessionSnapshot.QuestionType
    public let submittedAnswer: String
    public let requiresAssignmentCompletion: Bool

    public init(
        assignmentID: Int,
        questionType: LessonSessionSnapshot.QuestionType,
        submittedAnswer: String,
        requiresAssignmentCompletion: Bool
    ) {
        self.assignmentID = assignmentID
        self.questionType = questionType
        self.submittedAnswer = submittedAnswer
        self.requiresAssignmentCompletion = requiresAssignmentCompletion
    }
}

/// An incorrect lesson-quiz result that is waiting for the learner to continue.
public struct LessonGradedIncorrectAnswerSnapshot: Sendable, Codable, Hashable {
    public let assignmentID: Int
    public let questionType: LessonSessionSnapshot.QuestionType
    public let submittedAnswer: String
    public let expectedAnswer: String

    public init(
        assignmentID: Int,
        questionType: LessonSessionSnapshot.QuestionType,
        submittedAnswer: String,
        expectedAnswer: String
    ) {
        self.assignmentID = assignmentID
        self.questionType = questionType
        self.submittedAnswer = submittedAnswer
        self.expectedAnswer = expectedAnswer
    }
}

/// Minimal persisted position for an interrupted native lesson batch.
public struct LessonSessionSnapshot: Sendable, Codable, Hashable {
    public enum Phase: String, Sendable, Codable {
        case studying
        case quizzing
    }

    public enum QuestionType: String, Sendable, Codable {
        case meaning
        case reading
    }

    public enum CompletionIntentState: String, Sendable, Codable {
        case unknown
        case confirmedNotStarted
    }

    public let remainingAssignmentIDs: [Int]
    public let totalAssignmentCount: Int
    public let phase: Phase
    public let questionType: QuestionType
    public let currentStudyAssignmentID: Int?
    public let quizPrompts: [LessonQuizPromptSnapshot]?
    public let draftAnswer: String?
    public let pendingCompletionAssignmentID: Int?
    public let pendingCompletionStartedAt: Date?
    private let persistedCompletionIntentState: CompletionIntentState?
    public let submissionErrorMessage: String?
    public let gradedCorrectAnswer: LessonGradedCorrectAnswerSnapshot?
    public let gradedIncorrectAnswer: LessonGradedIncorrectAnswerSnapshot?

    public init(
        remainingAssignmentIDs: [Int],
        totalAssignmentCount: Int? = nil,
        phase: Phase,
        questionType: QuestionType,
        currentStudyAssignmentID: Int? = nil,
        quizPrompts: [LessonQuizPromptSnapshot]? = nil,
        draftAnswer: String? = nil,
        pendingCompletionAssignmentID: Int? = nil,
        pendingCompletionStartedAt: Date? = nil,
        completionIntentState: CompletionIntentState? = nil,
        submissionErrorMessage: String? = nil,
        gradedCorrectAnswer: LessonGradedCorrectAnswerSnapshot? = nil,
        gradedIncorrectAnswer: LessonGradedIncorrectAnswerSnapshot? = nil
    ) {
        self.remainingAssignmentIDs = remainingAssignmentIDs
        self.totalAssignmentCount = totalAssignmentCount ?? remainingAssignmentIDs.count
        self.phase = phase
        self.questionType = questionType
        self.currentStudyAssignmentID = currentStudyAssignmentID
        self.quizPrompts = quizPrompts
        self.draftAnswer = draftAnswer
        self.pendingCompletionAssignmentID = pendingCompletionAssignmentID
        self.pendingCompletionStartedAt = pendingCompletionAssignmentID == nil
            ? nil
            : pendingCompletionStartedAt
        persistedCompletionIntentState = pendingCompletionAssignmentID == nil
            ? nil
            : completionIntentState ?? .unknown
        self.submissionErrorMessage = submissionErrorMessage
        self.gradedCorrectAnswer = gradedCorrectAnswer
        self.gradedIncorrectAnswer = gradedIncorrectAnswer
    }

    public var completionIntentState: CompletionIntentState? {
        guard pendingCompletionAssignmentID != nil else { return nil }
        return persistedCompletionIntentState ?? .unknown
    }

    private enum CodingKeys: String, CodingKey {
        case remainingAssignmentIDs
        case totalAssignmentCount
        case phase
        case questionType
        case currentStudyAssignmentID
        case quizPrompts
        case draftAnswer
        case pendingCompletionAssignmentID
        case pendingCompletionStartedAt
        case persistedCompletionIntentState = "completionIntentState"
        case submissionErrorMessage
        case gradedCorrectAnswer
        case gradedIncorrectAnswer
    }
}
