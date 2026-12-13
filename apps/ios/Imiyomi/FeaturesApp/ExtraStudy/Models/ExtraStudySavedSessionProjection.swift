import Foundation
import WaniKaniCore

extension ExtraStudyRetryGuidance {
    var message: String {
        switch self {
        case .useKanaOnly:
            "Use kana for the reading. Remove any remaining letters, numbers, or punctuation and try again."
        case .useSmallKana:
            "That reading needs a small kana. Check the reading and try again."
        case .useAcceptedKanjiReading:
            "That is another reading of this kanji. Try the reading WaniKani asks for."
        case .includeVerbPrefix:
            "This is a verb meaning. Include “to” and try again."
        case .useReadingNotMeaning:
            "WaniKani is looking for the reading, not the meaning. Try the reading again."
        case .useMeaningNotReading:
            "WaniKani is looking for the meaning, not the reading. Try the meaning again."
        }
    }
}

extension ExtraStudySessionSnapshot {
    var savedSessionProjection: ExtraStudySavedSessionProjection? {
        ExtraStudySavedSessionProjection(snapshot: self)
    }
}

/// A read-only summary of persisted Extra Study progress for surfaces outside the quiz.
///
/// The projection uses the original saved queue rather than a newly refreshed mode count,
/// so an interrupted session keeps a stable denominator. Invalid progress fails closed
/// instead of exposing a misleading Dashboard count.
struct ExtraStudySavedSessionProjection: Equatable, Sendable {
    let mode: ExtraStudyMode
    let remainingSubjectCount: Int
    let originalSubjectCount: Int
    let isCompleted: Bool

    var progressText: String {
        "\(remainingSubjectCount) of \(originalSubjectCount) items left"
    }

    init?(snapshot: ExtraStudySessionSnapshot) {
        guard let mode = snapshot.mode,
              let queueSubjects = snapshot.queueSubjects else {
            return nil
        }

        let subjectIDs = snapshot.queueSubjectIDs
        let originalSubjectCount = subjectIDs.count
        guard originalSubjectCount > 0,
              Set(subjectIDs).count == originalSubjectCount,
              queueSubjects.map(\.id) == subjectIDs,
              queueSubjects.allSatisfy(Self.isValidPersistedSubject),
              snapshot.currentIndex >= 0,
              snapshot.currentIndex <= originalSubjectCount,
              snapshot.completedQuestionCount >= 0,
              snapshot.completedSubjectCount >= 0 else {
            return nil
        }

        let completedQueueQuestionCount = queueSubjects
            .prefix(snapshot.currentIndex)
            .reduce(into: 0) { count, subject in
                count += Self.requiresReadingQuestion(for: subject) ? 2 : 1
            }

        let isCompleted: Bool
        switch snapshot.phase {
        case .active:
            guard queueSubjects.indices.contains(snapshot.currentIndex),
                  snapshot.completedSubjectCount == snapshot.currentIndex,
                  Self.hasValidAnswerState(snapshot) else {
                return nil
            }

            let currentSubject = queueSubjects[snapshot.currentIndex]
            var expectedQuestionCount = completedQueueQuestionCount
            switch snapshot.questionType {
            case .meaning:
                if snapshot.feedback == .correct {
                    expectedQuestionCount += 1
                }
            case .reading:
                guard Self.requiresReadingQuestion(for: currentSubject) else { return nil }
                expectedQuestionCount += 1
                if snapshot.feedback == .correct {
                    expectedQuestionCount += 1
                }
            }
            guard snapshot.completedQuestionCount == expectedQuestionCount else { return nil }
            isCompleted = false
        case .completed:
            let expectedQuestionCount = queueSubjects.reduce(into: 0) { count, subject in
                count += Self.requiresReadingQuestion(for: subject) ? 2 : 1
            }
            guard snapshot.currentIndex == originalSubjectCount,
                  snapshot.completedSubjectCount == originalSubjectCount,
                  snapshot.completedQuestionCount == expectedQuestionCount,
                  snapshot.questionType == .meaning,
                  snapshot.feedback == .none,
                  snapshot.userAnswer.isEmpty else {
                return nil
            }
            isCompleted = true
        case .rollover:
            return nil
        }

        self.mode = mode
        remainingSubjectCount = originalSubjectCount - snapshot.currentIndex
        self.originalSubjectCount = originalSubjectCount
        self.isCompleted = isCompleted
    }

    private static func isValidPersistedSubject(_ subject: ExtraStudySessionSubject) -> Bool {
        subject.id > 0
            && !subject.object.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !subject.slug.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && subject.level > 0
            && subject.meanings.contains {
                $0.isAcceptedAnswer
                    && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
    }

    private static func requiresReadingQuestion(for subject: ExtraStudySessionSubject) -> Bool {
        subject.readings.contains {
            $0.isAcceptedAnswer
                && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    private static func hasValidAnswerState(_ snapshot: ExtraStudySessionSnapshot) -> Bool {
        let trimmedAnswer = snapshot.userAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
        switch snapshot.feedback {
        case .none:
            return true
        case .correct:
            return !trimmedAnswer.isEmpty
        case let .incorrect(expected):
            return !trimmedAnswer.isEmpty
                && !expected.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .guidance:
            return !trimmedAnswer.isEmpty
        }
    }
}
