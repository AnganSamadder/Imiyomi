import Foundation
import WaniKaniCore

struct ExtraStudySessionSubject: Codable, Equatable, Sendable {
    struct Meaning: Codable, Equatable, Sendable {
        let text: String
        let isPrimary: Bool
        let isAcceptedAnswer: Bool
    }

    struct Reading: Codable, Equatable, Sendable {
        let text: String
        let isPrimary: Bool
        let isAcceptedAnswer: Bool
        let type: String?
    }

    let id: Int
    let object: String
    let characters: String?
    let characterImages: [CharacterImage]?
    let slug: String
    let level: Int
    let meanings: [Meaning]
    let readings: [Reading]
    let meaningMnemonic: String?
    let meaningHint: String?
    let readingMnemonic: String?
    let readingHint: String?
    let pronunciationAudios: [PronunciationAudio]
    let auxiliaryMeanings: [AuxiliaryMeaning]?
    let contextSentences: [ContextSentence]?
    let partsOfSpeech: [String]?

    init(subject: SubjectSnapshot) {
        id = subject.id
        object = subject.object
        characters = subject.characters
        characterImages = subject.characterImages
        slug = subject.slug
        level = subject.level
        meanings = subject.meanings.map {
            Meaning(text: $0.meaning, isPrimary: $0.primary, isAcceptedAnswer: $0.acceptedAnswer)
        }
        readings = subject.readings.map {
            Reading(
                text: $0.reading,
                isPrimary: $0.primary,
                isAcceptedAnswer: $0.acceptedAnswer,
                type: $0.type
            )
        }
        meaningMnemonic = subject.meaningMnemonic
        meaningHint = subject.meaningHint
        readingMnemonic = subject.readingMnemonic
        readingHint = subject.readingHint
        pronunciationAudios = subject.pronunciationAudios
        auxiliaryMeanings = subject.auxiliaryMeanings
        contextSentences = subject.contextSentences
        partsOfSpeech = subject.partsOfSpeech
    }

    var subject: SubjectSnapshot {
        SubjectSnapshot(
            id: id,
            object: object,
            characters: characters,
            characterImages: characterImages ?? [],
            slug: slug,
            level: level,
            meanings: meanings.map {
                MeaningSnapshot(
                    meaning: $0.text,
                    primary: $0.isPrimary,
                    acceptedAnswer: $0.isAcceptedAnswer
                )
            },
            readings: readings.map {
                ReadingSnapshot(
                    reading: $0.text,
                    primary: $0.isPrimary,
                    acceptedAnswer: $0.isAcceptedAnswer,
                    type: $0.type
                )
            },
            meaningMnemonic: meaningMnemonic,
            meaningHint: meaningHint,
            readingMnemonic: readingMnemonic,
            readingHint: readingHint,
            auxiliaryMeanings: auxiliaryMeanings ?? [],
            contextSentences: contextSentences ?? [],
            pronunciationAudios: pronunciationAudios,
            partsOfSpeech: partsOfSpeech ?? []
        )
    }
}

enum ExtraStudyRetryGuidance: String, Codable, Equatable, Sendable {
    case useKanaOnly
    case useSmallKana
    case useAcceptedKanjiReading
    case includeVerbPrefix
    case useReadingNotMeaning
    case useMeaningNotReading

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

struct ExtraStudySessionSnapshot: Codable, Equatable, Sendable {
    enum Phase: String, Codable, Sendable {
        case active
        case completed
        case rollover
    }

    enum QuestionType: String, Codable, Sendable {
        case meaning
        case reading
    }

    enum Feedback: Codable, Equatable, Sendable {
        case none
        case correct
        case incorrect(expected: String)
        case guidance(ExtraStudyRetryGuidance)
    }

    let phase: Phase
    let modeRawValue: String
    let queueSubjectIDs: [Int]
    let queueSubjects: [ExtraStudySessionSubject]?
    let currentIndex: Int
    let questionType: QuestionType
    let feedback: Feedback
    let userAnswer: String
    let completedQuestionCount: Int
    let completedSubjectCount: Int
    let pronunciationSelectionSeed: Int?
    let pendingRolloverSubjectIDsByModeRawValue: [String: [Int]]?

    init(
        phase: Phase,
        modeRawValue: String,
        queueSubjectIDs: [Int],
        queueSubjects: [ExtraStudySessionSubject]? = nil,
        currentIndex: Int,
        questionType: QuestionType,
        feedback: Feedback,
        userAnswer: String,
        completedQuestionCount: Int,
        completedSubjectCount: Int,
        pronunciationSelectionSeed: Int? = nil,
        pendingRolloverSubjectIDsByModeRawValue: [String: [Int]]? = nil
    ) {
        self.phase = phase
        self.modeRawValue = modeRawValue
        self.queueSubjectIDs = queueSubjectIDs
        self.queueSubjects = queueSubjects
        self.currentIndex = currentIndex
        self.questionType = questionType
        self.feedback = feedback
        self.userAnswer = userAnswer
        self.completedQuestionCount = completedQuestionCount
        self.completedSubjectCount = completedSubjectCount
        self.pronunciationSelectionSeed = pronunciationSelectionSeed
        self.pendingRolloverSubjectIDsByModeRawValue = pendingRolloverSubjectIDsByModeRawValue
    }

    var mode: ExtraStudyMode? {
        ExtraStudyMode(rawValue: modeRawValue)
    }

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
