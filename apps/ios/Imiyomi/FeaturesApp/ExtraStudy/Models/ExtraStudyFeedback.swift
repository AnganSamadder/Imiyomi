import WaniKaniCore

extension ExtraStudyViewModel.Feedback {
    static func grade(
        _ userAnswer: String, for subject: SubjectSnapshot,
        questionKind: AnswerChecker.QuestionKind, expected: String
    ) -> Self {
        let whitelistedMeanings = subject.auxiliaryMeanings
            .filter { $0.type == "whitelist" }
            .map(\.meaning)
        let blacklistedMeanings = subject.auxiliaryMeanings
            .filter { $0.type == "blacklist" }
            .map(\.meaning)
        let evaluation = AnswerChecker.evaluate(
            userAnswer,
            for: subject,
            questionKind: questionKind,
            userSynonyms: questionKind == .reading
                ? whitelistedMeanings + blacklistedMeanings
                : []
        )

        switch evaluation {
        case .correct, .whitelistedMeaning, .userSynonym, .meaningWithTypo:
            return .correct
        case .blacklistedMeaning, .incorrect:
            return .incorrect(expected: expected)
        case .smallKanaMismatch:
            return .guidance(.useSmallKana)
        case .invalidReadingCharacters:
            return .guidance(.useKanaOnly)
        case .alternateKanjiReading:
            return .guidance(.useAcceptedKanjiReading)
        case .verbPrefixMissing:
            return .guidance(.includeVerbPrefix)
        case .meaningEnteredForReading:
            return .guidance(.useReadingNotMeaning)
        case .readingEnteredForMeaning:
            return .guidance(.useMeaningNotReading)
        }
    }
}
