/// Shared by ordinary Extra Study and its temporary pair quiz. Practice preferences
/// change retry guidance without changing the underlying review checker.
public struct ExtraStudyGrade: Equatable, Sendable {
    public let evaluation: AnswerChecker.Evaluation
    public let guidance: ExtraStudyRetryGuidance?
    public let submittedAnswer: String

    public var isCorrect: Bool { guidance == nil && evaluation.isCorrect }
    public var keepsDraft: Bool { guidance != nil }

    public static func readingScript(for subject: SubjectSnapshot?) -> RomajiKanaConverter.KanaScript {
        let type = subject?.readings.first(where: \.primary)?.type
        return type?.lowercased() == "onyomi" ? .katakana : .hiragana
    }

    public init(
        _ answer: String, for subject: SubjectSnapshot, kind: AnswerChecker.QuestionKind,
        requiresExactSpelling: Bool
    ) {
        evaluation = AnswerChecker.evaluateExtraStudy(answer, for: subject, questionKind: kind)
        switch evaluation {
        case .meaningWithTypo where requiresExactSpelling: guidance = .checkSpelling
        case .smallKanaMismatch: guidance = .useSmallKana
        case .invalidReadingCharacters: guidance = .useKanaOnly
        case .alternateKanjiReading: guidance = .useAcceptedKanjiReading
        case .verbPrefixMissing: guidance = .includeVerbPrefix
        case .meaningEnteredForReading: guidance = .useReadingNotMeaning
        case .readingEnteredForMeaning: guidance = .useMeaningNotReading
        case .correct, .whitelistedMeaning, .userSynonym, .meaningWithTypo, .blacklistedMeaning, .incorrect:
            guidance = nil
        }
        // Leave unfinished input editable until the reading actually receives a grade.
        if kind == .reading, guidance == nil {
            submittedAnswer = RomajiKanaConverter.convert(answer, targetScript: Self.readingScript(for: subject))
        } else {
            submittedAnswer = answer
        }
    }
}
