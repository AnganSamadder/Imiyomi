import Foundation

/// Engine for checking user answers against accepted meanings and readings
public struct AnswerChecker: Sendable {

    /// The answer domain requested by the current study prompt.
    public enum QuestionKind: Equatable, Sendable {
        case meaning
        case reading
    }

    public enum Evaluation: Equatable, Sendable {
        /// A server-provided accepted meaning or reading matched.
        case correct
        /// A server auxiliary meaning explicitly typed `whitelist` matched.
        case whitelistedMeaning
        /// A locally stored user meaning synonym matched.
        case userSynonym
        /// A server auxiliary meaning explicitly typed `blacklist` matched.
        case blacklistedMeaning
        case incorrect
        case smallKanaMismatch
        /// A known kanji reading matched, but the API does not accept it here.
        case alternateKanjiReading
        case verbPrefixMissing
        case meaningEnteredForReading
        case readingEnteredForMeaning

        public var isCorrect: Bool {
            switch self {
            case .correct, .whitelistedMeaning, .userSynonym:
                return true
            case .blacklistedMeaning, .incorrect, .smallKanaMismatch, .alternateKanjiReading,
                 .verbPrefixMissing, .meaningEnteredForReading, .readingEnteredForMeaning:
                return false
            }
        }

        /// Whether the answer belongs to the complementary domain and should be
        /// corrected without grading the attempt.
        public var requiresQuestionKindCorrection: Bool {
            switch self {
            case .meaningEnteredForReading, .readingEnteredForMeaning:
                return true
            case .correct, .whitelistedMeaning, .userSynonym, .blacklistedMeaning,
                 .incorrect, .smallKanaMismatch, .alternateKanjiReading, .verbPrefixMissing:
                return false
            }
        }

        /// Whether a documented correction should leave the prompt editable
        /// without recording a graded attempt.
        /// Blacklisted meanings are typed for source-aware feedback but are
        /// graded incorrect like any other rejected meaning.
        public var requiresNonGradedRetry: Bool {
            switch self {
            case .meaningEnteredForReading, .readingEnteredForMeaning,
                 .smallKanaMismatch, .alternateKanjiReading, .verbPrefixMissing:
                return true
            case .correct, .whitelistedMeaning, .userSynonym, .blacklistedMeaning, .incorrect:
                return false
            }
        }
    }

    /// Normalizes user input for comparison
    private static func normalize(_ input: String) -> String {
        input
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: ".", with: "")
    }

    /// Checks if the user's answer matches any of the accepted answers
    /// - Parameters:
    ///   - userAnswer: The user's input
    ///   - acceptedAnswers: Array of accepted answer strings
    /// - Returns: True if the answer matches (case-insensitive, trimmed)
    public static func checkAnswer(_ userAnswer: String, against acceptedAnswers: [String]) -> Bool {
        let normalizedUser = normalize(userAnswer)
        guard !normalizedUser.isEmpty else { return false }

        return acceptedAnswers.contains { accepted in
            normalize(accepted) == normalizedUser
        }
    }

    /// Evaluates the current question before checking whether an otherwise
    /// incorrect answer belongs to the complementary answer domain.
    ///
    /// Current-kind precedence is intentional: an answer accepted for the
    /// requested kind remains correct even if it is also accepted for the other
    /// kind. Complementary matching reuses the exact meaning and reading
    /// normalization paths and therefore does not broaden either domain.
    public static func evaluate(
        _ userAnswer: String,
        for subject: SubjectSnapshot,
        questionKind: QuestionKind,
        userSynonyms: [String] = []
    ) -> Evaluation {
        switch questionKind {
        case .meaning:
            let currentEvaluation = evaluateMeaning(
                userAnswer,
                for: subject,
                userSynonyms: userSynonyms
            )
            guard currentEvaluation == .incorrect else { return currentEvaluation }
            return evaluateReading(userAnswer, for: subject) == .correct
                ? .readingEnteredForMeaning
                : .incorrect

        case .reading:
            let currentEvaluation = evaluateReading(userAnswer, for: subject)
            guard currentEvaluation == .incorrect else { return currentEvaluation }
            let acceptedMeanings = acceptedMeaningAnswers(
                for: subject,
                userSynonyms: userSynonyms
            )
            let matchesUnconvertedMeaning = evaluateMeaning(
                userAnswer,
                for: subject,
                userSynonyms: userSynonyms
            ).isCorrect
            return matchesUnconvertedMeaning
                || checkMeaningAfterReadingInputConversion(
                    userAnswer,
                    against: acceptedMeanings
                )
                ? .meaningEnteredForReading
                : .incorrect
        }
    }

    /// Checks if a meaning answer is correct
    /// - Parameters:
    ///   - userAnswer: The user's input
    ///   - subject: The subject snapshot containing accepted meanings
    ///   - userSynonyms: Optional user-defined meaning synonyms
    /// - Returns: True if the answer matches an accepted meaning
    public static func checkMeaning(
        _ userAnswer: String,
        for subject: SubjectSnapshot,
        userSynonyms: [String] = []
    ) -> Bool {
        evaluateMeaning(userAnswer, for: subject, userSynonyms: userSynonyms).isCorrect
    }

    /// Evaluates a meaning while preserving the website's actionable verb hint.
    public static func evaluateMeaning(
        _ userAnswer: String,
        for subject: SubjectSnapshot,
        userSynonyms: [String] = []
    ) -> Evaluation {
        if checkAnswer(userAnswer, against: subject.acceptedMeanings) {
            return .correct
        }

        let whitelistedMeanings = auxiliaryMeanings(ofType: "whitelist", for: subject)
        if checkAnswer(userAnswer, against: whitelistedMeanings) {
            return .whitelistedMeaning
        }

        if checkAnswer(userAnswer, against: userSynonyms) {
            return .userSynonym
        }

        let blacklistedMeanings = auxiliaryMeanings(ofType: "blacklist", for: subject)
        if checkAnswer(userAnswer, against: blacklistedMeanings) {
            return .blacklistedMeaning
        }

        let isVerb = subject.partsOfSpeech.contains {
            $0.localizedCaseInsensitiveContains("verb")
        }
        let normalizedUser = normalize(userAnswer)
        let acceptedAnswers = subject.acceptedMeanings + whitelistedMeanings + userSynonyms
        if isVerb,
           acceptedAnswers.contains(where: { accepted in
               let normalizedAccepted = normalize(accepted)
               return normalizedAccepted.hasPrefix("to ")
                   && String(normalizedAccepted.dropFirst(3)) == normalizedUser
           }) {
            return .verbPrefixMissing
        }

        return .incorrect
    }

    /// Only the two documented server types participate in grading. An unknown
    /// type is deliberately ignored so future wire values cannot silently turn
    /// into accepted answers.
    private static func auxiliaryMeanings(
        ofType type: String,
        for subject: SubjectSnapshot
    ) -> [String] {
        subject.auxiliaryMeanings
            .filter { $0.type == type }
            .map(\.meaning)
    }

    private static func acceptedMeaningAnswers(
        for subject: SubjectSnapshot,
        userSynonyms: [String]
    ) -> [String] {
        subject.acceptedMeanings
            + auxiliaryMeanings(ofType: "whitelist", for: subject)
            + userSynonyms
    }

    /// Checks if a reading answer is correct
    /// - Parameters:
    ///   - userAnswer: The user's input
    ///   - subject: The subject snapshot containing accepted readings
    /// - Returns: True if the answer matches an accepted reading
    public static func checkReading(_ userAnswer: String, for subject: SubjectSnapshot) -> Bool {
        evaluateReading(userAnswer, for: subject).isCorrect
    }

    /// Checks if a reading answer is correct, also trying romaji-to-kana conversion.
    /// Attempts: raw input, hiragana conversion, katakana conversion.
    public static func checkReadingWithRomaji(_ userAnswer: String, for subject: SubjectSnapshot) -> Bool {
        evaluateReading(userAnswer, for: subject).isCorrect
    }

    /// Evaluates a reading and distinguishes a large-kana typo from a generic miss.
    public static func evaluateReading(_ userAnswer: String, for subject: SubjectSnapshot) -> Evaluation {
        let candidates = [
            userAnswer,
            RomajiKanaConverter.convert(userAnswer, targetScript: .hiragana),
            RomajiKanaConverter.convert(userAnswer, targetScript: .katakana)
        ]

        if candidates.contains(where: { checkReadingAnswer($0, against: subject.acceptedReadings) }) {
            return .correct
        }

        // Known alternate kanji readings need guidance, not an SRS penalty.
        // Keep accepted_answer authoritative, including non-primary answers.
        if subject.object == "kanji",
           candidates.contains(where: {
               checkReadingAnswer($0, against: subject.readings.filter { !$0.acceptedAnswer }.map(\.reading))
           }) {
            return .alternateKanjiReading
        }

        let acceptedCollapsed = Set(subject.acceptedReadings.map { collapseSmallKana(normalizeReading($0)) })
        if candidates.contains(where: { candidate in
            let normalized = normalizeReading(candidate)
            return acceptedCollapsed.contains(collapseSmallKana(normalized))
                && !subject.acceptedReadings.contains { normalizeReading($0) == normalized }
        }) {
            return .smallKanaMismatch
        }

        return .incorrect
    }

    /// Reading comparisons should be script-insensitive (hiragana/katakana).
    /// This lets us display onyomi as katakana while still accepting equivalent hiragana internally.
    private static func checkReadingAnswer(_ userAnswer: String, against acceptedAnswers: [String]) -> Bool {
        let normalizedUser = normalizeReading(userAnswer)
        guard !normalizedUser.isEmpty else { return false }

        return acceptedAnswers.contains { accepted in
            normalizeReading(accepted) == normalizedUser
        }
    }

    private static func normalizeReading(_ input: String) -> String {
        let cleaned = input
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: ".", with: "")
        return cleaned.applyingTransform(.hiraganaToKatakana, reverse: true) ?? cleaned
    }

    /// The native Reading field converts every keyboard edit to kana before its
    /// binding reaches the checker. Compare the displayed value with accepted
    /// meanings passed through that same transform so an English meaning still
    /// receives the non-graded question-kind correction.
    private static func checkMeaningAfterReadingInputConversion(
        _ userAnswer: String,
        against acceptedMeanings: [String]
    ) -> Bool {
        let convertedMeanings = acceptedMeanings.flatMap { meaning in
            let normalizedMeaning = normalize(meaning)
            return [
                readingFieldDisplayValue(for: normalizedMeaning, targetScript: .hiragana),
                readingFieldDisplayValue(for: normalizedMeaning, targetScript: .katakana)
            ]
        }
        return checkReadingAnswer(userAnswer, against: convertedMeanings)
    }

    /// `RomajiTextField` replaces its bound display value after every accepted
    /// keyboard edit. Use the same unfinished-n rule so meaning-in-reading
    /// guidance matches what the user actually sees, including pending clusters.
    private static func readingFieldDisplayValue(
        for rawInput: String,
        targetScript: RomajiKanaConverter.KanaScript
    ) -> String {
        rawInput.reduce(into: "") { displayedText, character in
            displayedText = RomajiKanaConverter.convert(
                displayedText + String(character),
                targetScript: targetScript,
                finalizeTrailingN: false
            )
        }
    }

    private static func collapseSmallKana(_ input: String) -> String {
        input
            .replacingOccurrences(of: "ゃ", with: "や")
            .replacingOccurrences(of: "ゅ", with: "ゆ")
            .replacingOccurrences(of: "ょ", with: "よ")
            .replacingOccurrences(of: "ャ", with: "ヤ")
            .replacingOccurrences(of: "ュ", with: "ユ")
            .replacingOccurrences(of: "ョ", with: "ヨ")
    }
}
