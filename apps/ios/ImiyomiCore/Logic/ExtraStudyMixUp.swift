import Foundation

/// A one-shot lookup for an already graded Extra Study prompt. Never part of the saved queue.
public struct ExtraStudyMixUp: Equatable, Sendable {
    public struct Item: Identifiable, Sendable {
        public let subject: SubjectSnapshot
        public let answer: String
        public let matchedSynonym: String?

        public var id: Int { subject.id }
    }

    public enum Result: Sendable {
        case belongsToPrompt
        case matches(prompt: Item, alternatives: [Item])
        case noMatch
    }

    public let prompt: SubjectSnapshot
    public let answer: String
    public let kind: AnswerChecker.QuestionKind

    private let requiresExactSpelling: Bool

    public init(
        prompt: SubjectSnapshot, answer: String, kind: AnswerChecker.QuestionKind,
        requiresExactSpelling: Bool = false
    ) {
        self.prompt = prompt
        self.answer = answer
        self.kind = kind
        self.requiresExactSpelling = requiresExactSpelling
    }

    public func find(
        in learned: some Sequence<SubjectSnapshot>,
        synonyms: [Int: [String]] = [:]
    ) throws -> Result {
        let evaluation = AnswerChecker.evaluateExtraStudy(answer, for: prompt, questionKind: kind)
        guard evaluation == .incorrect || evaluation == .blacklistedMeaning else { return .belongsToPrompt }
        // A personal synonym can rule out a mix-up, but never override practice guidance or a blacklist.
        if evaluation == .incorrect, let promptSynonyms = synonyms[prompt.id], !promptSynonyms.isEmpty,
           AnswerChecker.evaluate(answer, for: prompt, questionKind: kind, userSynonyms: promptSynonyms) != .incorrect {
            return .belongsToPrompt
        }
        let expected: String?
        let key: String
        switch kind {
        case .meaning:
            expected = prompt.meanings.first { $0.primary && $0.acceptedAnswer }?.meaning
                ?? prompt.acceptedMeanings.first
            key = AnswerChecker.normalizeMeaning(answer)
        case .reading:
            expected = prompt.readings.first { $0.primary && $0.acceptedAnswer }?.reading
                ?? prompt.acceptedReadings.first
            let kana = RomajiKanaConverter.convert(answer, targetScript: .hiragana).filter { !$0.isWhitespace }
            key = AnswerChecker.normalizeReading(kana)
        }
        guard let expected, !key.isEmpty, let glyph = prompt.characters, !glyph.isEmpty else { return .noMatch }

        // Saved prompts omit component IDs. Resolve the relationship from the same
        // learned catalog regardless of whether the kanji or the word appears first.
        var readingContext = prompt
        var relatedKanji: [SubjectSnapshot] = []
        var seen = Set<Int>()
        var alternatives: [Item] = []
        for subject in learned {
            try Task.checkCancellation()
            guard subject.catalogState != .locked, subject.catalogState != .inLessons,
                  let characters = subject.characters, !characters.isEmpty,
                  seen.insert(subject.id).inserted else { continue }
            if subject.id == prompt.id {
                if characters == glyph, subject.object == prompt.object, !subject.componentSubjectIDs.isEmpty {
                    readingContext = subject
                }
                continue
            }
            if characters == glyph {
                guard subject.object != prompt.object else { continue }
                if kind == .reading, subject.object == "kanji" { relatedKanji.append(subject) }
            }
            var matchedSynonym: String?
            let match: String?
            switch kind {
            case .meaning:
                guard !subject.auxiliaryMeanings.contains(where: {
                    $0.type == "blacklist" && AnswerChecker.normalizeMeaning($0.meaning) == key
                }) else { continue }
                let accepted = AnswerChecker.acceptedMeaningAnswers(for: subject, userSynonyms: [])
                if let exact = accepted.first(where: { AnswerChecker.normalizeMeaning($0) == key }) {
                    match = exact
                } else {
                    // A personal synonym can identify a pair, but Extra Study expects a built-in meaning.
                    guard let synonym = synonyms[subject.id]?.first(where: {
                        AnswerChecker.normalizeMeaning($0) == key
                    }) else { continue }
                    matchedSynonym = synonym
                    match = subject.meanings.first { $0.primary && $0.acceptedAnswer }?.meaning ?? accepted.first
                }
            case .reading:
                match = subject.acceptedReadings.first { AnswerChecker.normalizeReading($0) == key }
            }
            guard let match else { continue }
            alternatives.append(Item(subject: subject, answer: match, matchedSynonym: matchedSynonym))
        }
        if !relatedKanji.isEmpty,
           AnswerChecker.evaluateReading(answer, for: readingContext, relatedKanji: relatedKanji) == .alternateKanjiReading {
            return .belongsToPrompt
        }
        guard !alternatives.isEmpty else { return .noMatch }
        return .matches(
            prompt: Item(subject: prompt, answer: expected, matchedSynonym: nil),
            alternatives: alternatives.sorted { $0.id < $1.id }
        )
    }

    /// Both questions stay on the side that caused the mix-up.
    public struct Quiz {
        public let kind: AnswerChecker.QuestionKind
        public private(set) var current: Item
        private let other: Item
        public let requiresExactSpelling: Bool
        public private(set) var completed = 0
        public private(set) var feedback: ExtraStudyGrade?

        public init(prompt: Item, match: Item, query: ExtraStudyMixUp) {
            kind = query.kind
            requiresExactSpelling = query.requiresExactSpelling
            current = match
            other = prompt
        }

        public mutating func submit(_ answer: String) {
            guard completed < 2, feedback == nil,
                  !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            feedback = ExtraStudyGrade(
                answer, for: current.subject, kind: kind, requiresExactSpelling: requiresExactSpelling
            )
        }

        public mutating func advance() {
            guard let feedback else { return }
            if feedback.isCorrect {
                completed += 1
                current = other
            }
            self.feedback = nil
        }
    }
}
