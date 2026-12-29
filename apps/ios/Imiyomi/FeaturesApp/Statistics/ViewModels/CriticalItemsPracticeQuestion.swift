import WaniKaniCore

extension CriticalItemsPractice.Question {
    var title: String {
        let type = SubjectDetailIdentityPresentation(subject: subject).subjectTypeLabel
        return "\(type) \(kind == .meaning ? "Meaning" : "Reading")"
    }

    var answerFieldLabel: String {
        "\(title) for \(subject.characters ?? "")"
    }

    func grade(_ answer: String) -> ExtraStudyViewModel.Feedback {
        // Match Extra Study’s cross-kind hints without opening a session or reading preferences.
        let hints = kind == .reading ? subject.auxiliaryMeanings
            .filter { $0.type == "whitelist" || $0.type == "blacklist" }
            .map(\.meaning) : []
        let evaluation = AnswerChecker.evaluate(
            answer, for: subject, questionKind: kind, userSynonyms: hints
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
