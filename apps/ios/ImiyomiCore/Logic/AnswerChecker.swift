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
        /// An accepted meaning matched within the website's spelling tolerance.
        case meaningWithTypo
        /// A server auxiliary meaning explicitly typed `blacklist` matched.
        case blacklistedMeaning
        case incorrect
        case smallKanaMismatch
        /// A known kanji reading matched, but is not accepted for this prompt.
        case alternateKanjiReading
        /// Reading input still contains non-kana after romaji conversion.
        case invalidReadingCharacters
        case verbPrefixMissing
        case meaningEnteredForReading
        case readingEnteredForMeaning

        public var isCorrect: Bool {
            switch self {
            case .correct, .whitelistedMeaning, .userSynonym, .meaningWithTypo:
                return true
            case .blacklistedMeaning, .incorrect, .smallKanaMismatch, .alternateKanjiReading, .invalidReadingCharacters,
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
            case .correct, .whitelistedMeaning, .userSynonym, .meaningWithTypo, .blacklistedMeaning,
                 .incorrect, .smallKanaMismatch, .alternateKanjiReading, .invalidReadingCharacters, .verbPrefixMissing:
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
                 .smallKanaMismatch, .alternateKanjiReading, .invalidReadingCharacters, .verbPrefixMissing:
                return true
            case .correct, .whitelistedMeaning, .userSynonym, .meaningWithTypo, .blacklistedMeaning, .incorrect:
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
            guard currentEvaluation == .incorrect || currentEvaluation == .invalidReadingCharacters else { return currentEvaluation }
            let acceptedMeanings = acceptedMeaningAnswers(
                for: subject,
                userSynonyms: userSynonyms
            )
            // Typo tolerance belongs to meaning grading, not cross-kind hints.
            let matchesUnconvertedMeaning = matchesMeaningExactly(userAnswer, against: acceptedMeanings)
                && !matchesMeaningExactly(userAnswer, against: auxiliaryMeanings(ofType: "blacklist", for: subject))
            return matchesUnconvertedMeaning
                || checkMeaningAfterReadingInputConversion(
                    userAnswer,
                    against: acceptedMeanings
                )
                ? .meaningEnteredForReading
                : currentEvaluation
        }
    }

    /// Extra Study can point out a rejected meaning on a Reading prompt without
    /// accepting it as a synonym or overriding a reading-specific correction.
    public static func evaluateExtraStudy(
        _ userAnswer: String,
        for subject: SubjectSnapshot,
        questionKind: QuestionKind
    ) -> Evaluation {
        let result = evaluate(userAnswer, for: subject, questionKind: questionKind)
        // In practice, an exact accepted server meaning wins over a contradictory auxiliary entry.
        if questionKind == .meaning, result == .blacklistedMeaning,
           matchesMeaningExactly(userAnswer, against: subject.acceptedMeanings) {
            return .correct
        }
        guard questionKind == .reading, result == .incorrect || result == .invalidReadingCharacters else {
            return result
        }
        let rejected = auxiliaryMeanings(ofType: "blacklist", for: subject)
        guard !rejected.isEmpty else { return result }
        // Match both a raw draft and the text converted by the native Reading field.
        if matchesMeaningExactly(userAnswer, against: rejected)
            || checkMeaningAfterReadingInputConversion(userAnswer, against: rejected) {
            return .meaningEnteredForReading
        }
        return result
    }

    /// Answer lists for Extra Study use the same normalization and precedence as
    /// practice grading. Show each meaning once, preferring its original spelling.
    public static func extraStudyAlternativeMeanings(
        for subject: SubjectSnapshot,
        excluding primary: String
    ) -> (accepted: [String], rejected: [String]) {
        var seen = Set([normalizeMeaning(primary)])
        func firstOccurrence(_ meaning: String) -> Bool {
            let key = normalizeMeaning(meaning)
            return !key.isEmpty && seen.insert(key).inserted
        }

        let blocked = auxiliaryMeanings(ofType: "blacklist", for: subject)
        let allowed = auxiliaryMeanings(ofType: "whitelist", for: subject).filter {
            !matchesMeaningExactly($0, against: blocked)
        }
        let accepted = (subject.acceptedMeanings + allowed).filter(firstOccurrence)
        let rejected = subject.meanings.filter { !$0.acceptedAnswer }.map(\.meaning)
        return (accepted, (rejected + blocked).filter(firstOccurrence))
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
        let normalizedUser = normalizeMeaning(userAnswer)
        guard !normalizedUser.isEmpty else { return .incorrect }
        // WaniKani blocks these even when a user added the same synonym.
        let blacklistedMeanings = auxiliaryMeanings(ofType: "blacklist", for: subject)
        if matchesMeaningExactly(userAnswer, against: blacklistedMeanings) {
            return .blacklistedMeaning
        }

        if matchesMeaningExactly(userAnswer, against: subject.acceptedMeanings) {
            return .correct
        }

        let whitelistedMeanings = auxiliaryMeanings(ofType: "whitelist", for: subject)
        if matchesMeaningExactly(userAnswer, against: whitelistedMeanings) {
            return .whitelistedMeaning
        }

        if matchesMeaningExactly(userAnswer, against: userSynonyms) {
            return .userSynonym
        }

        let acceptedAnswers = subject.acceptedMeanings + whitelistedMeanings + userSynonyms
        if meaningIsWithinSpellingTolerance(normalizedUser, acceptedAnswers: acceptedAnswers) {
            return .meaningWithTypo
        }

        let isVerb = subject.partsOfSpeech.contains {
            $0.localizedCaseInsensitiveContains("verb")
        }
        if isVerb,
           acceptedAnswers.contains(where: { accepted in
               let normalizedAccepted = normalizeMeaning(accepted)
               return normalizedAccepted.hasPrefix("to ")
                   && String(normalizedAccepted.dropFirst(3)) == normalizedUser
           }) {
            return .verbPrefixMissing
        }

        return .incorrect
    }

    private static func normalizeMeaning(_ input: String) -> String {
        input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            .replacingOccurrences(of: "-", with: " ")
            .filter { !".,'’/:".contains($0) }
    }

    private static func matchesMeaningExactly(_ input: String, against answers: [String]) -> Bool {
        let response = normalizeMeaning(input)
        return !response.isEmpty && answers.contains { normalizeMeaning($0) == response }
    }

    /// Uses the public website checker's edit-distance budget inspected 2026-10-15:
    /// `levenshtein_helpers-f82fa8fe.js` and `answer_checker-99ad8dfb.js`.
    /// Tolerance depends on the RESPONSE's UTF-16 length, not the expected answer.
    /// Readings and blocked meanings must never enter this path.
    private static func meaningIsWithinSpellingTolerance(_ response: String, acceptedAnswers: [String]) -> Bool {
        var answers = acceptedAnswers.map(normalizeMeaning).filter { !$0.isEmpty }
        let responseDigits = digitGroups(response)
        if !responseDigits.isEmpty {
            let numberedAnswers = answers.filter { !digitGroups($0).isEmpty }
            if !numberedAnswers.isEmpty {
                answers = numberedAnswers
                guard answers.contains(where: { digitGroups($0) == responseDigits }) else { return false }
            }
        }
        let length = response.utf16.count
        let tolerance: Int
        switch length {
        case 0...3: tolerance = 0
        case 4...5: tolerance = 1
        case 6...7: tolerance = 2
        default: tolerance = 2 + length / 7
        }
        let responseTokens = protectedMeaningTokens(response)
        return answers.contains {
            protectedMeaningTokens($0) == responseTokens
                && isWithinEditDistance(response, $0, tolerance: tolerance)
        }
    }

    /// Character distance alone can erase a negation or flip a comparison.
    /// Require these bounded, whole-word markers to survive fuzzy matching;
    /// this is not a general semantic comparison. Exact accepted answers have
    /// already returned before this guard, and other words retain typo tolerance.
    private static func protectedMeaningTokens(_ input: String) -> [String] {
        input.split { !$0.isLetter }.compactMap { token in
            switch token {
            case "no", "not", "nor", "never", "neither", "without",
                 "less", "more", "least", "most", "fewer", "greater", "minimum", "maximum":
                return String(token)
            // normalizeMeaning removes both straight and curly apostrophes.
            // Include the standard auxiliary contractions, not arbitrary -nt words.
            case "arent", "cant", "cannot", "couldnt", "didnt", "doesnt", "dont",
                 "hadnt", "hasnt", "havent", "isnt", "mustnt", "neednt", "shant",
                 "shouldnt", "wasnt", "werent", "wont", "wouldnt":
                return "not"
            default:
                return nil
            }
        }
    }

    private static func digitGroups(_ input: String) -> [String] {
        input.split { !$0.isASCII || !$0.isNumber }.map(String.init).sorted()
    }

    /// Optimal-string-alignment distance, including adjacent transpositions.
    /// Three rows avoid the website implementation's quadratic allocation.
    private static func isWithinEditDistance(_ input: String, _ answer: String, tolerance: Int) -> Bool {
        let source = Array(input.utf16)
        let target = Array(answer.utf16)
        guard abs(source.count - target.count) <= tolerance else { return false }
        guard !source.isEmpty, !target.isEmpty else { return source.count + target.count <= tolerance }
        var previous = Array(0...target.count)
        var previousPrevious = previous
        for i in 1...source.count {
            var current = Array(repeating: 0, count: target.count + 1)
            current[0] = i
            for j in 1...target.count {
                let cost = source[i - 1] == target[j - 1] ? 0 : 1
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
                if i > 1, j > 1, source[i - 1] == target[j - 2], source[i - 2] == target[j - 1] {
                    current[j] = min(current[j], previousPrevious[j - 2] + cost)
                }
            }
            previousPrevious = previous
            previous = current
        }
        return previous[target.count] <= tolerance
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

    /// Identifies the only possible kanji context for an identical, single-kanji vocabulary word.
    public static func vocabularyReadingComponentID(for subject: SubjectSnapshot) -> Int? {
        guard subject.object == "vocabulary", subject.characters?.count == 1,
              subject.acceptedReadings.contains(where: isKanaReading),
              subject.componentSubjectIDs.count == 1,
              let componentID = subject.componentSubjectIDs.first, componentID > 0 else { return nil }
        return componentID
    }

    /// Evaluates readings with optional cached kanji context for single-kanji vocabulary warnings.
    /// Context can only produce guidance, never make a rejected vocabulary reading correct.
    public static func evaluateReading(
        _ userAnswer: String,
        for subject: SubjectSnapshot,
        relatedKanji: [SubjectSnapshot] = []
    ) -> Evaluation {
        // Like the website's quiz input, validate the submitted kana BEFORE
        // grading. Finalize a terminal n, but never forgive leftover Latin text,
        // digits, kanji, or punctuation as an incorrect SRS attempt.
        let submittedReading = RomajiKanaConverter.convert(userAnswer, targetScript: .hiragana)
            .filter { !$0.isWhitespace }
            .precomposedStringWithCanonicalMapping
        guard !submittedReading.isEmpty, submittedReading.unicodeScalars.allSatisfy({ scalar in
            switch scalar.value {
            case 0x3041...0x3098, 0x309D...0x309F, 0x30A1...0x30FA, 0x30FC...0x30FF:
                return true
            default:
                return false
            }
        }) else { return .invalidReadingCharacters }
        let candidates = [
            submittedReading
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

        // The website warns only for vocabulary identical to one whole kanji.
        // Never mistake a component reading for a compound or okurigana word.
        if let componentID = vocabularyReadingComponentID(for: subject),
           let kanji = relatedKanji.first(where: { $0.id == componentID }),
           kanji.object == "kanji", kanji.characters == subject.characters,
           kanji.readings.contains(where: { reading in
               isKanaReading(reading.reading)
                   && checkReadingAnswer(submittedReading, against: [reading.reading])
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

    private static func isKanaReading(_ reading: String) -> Bool {
        !reading.isEmpty && reading.unicodeScalars.allSatisfy { scalar in
            switch scalar.value {
            case 0x3041...0x3098, 0x309D...0x309F, 0x30A1...0x30FA, 0x30FC...0x30FF: true
            default: false
            }
        }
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
