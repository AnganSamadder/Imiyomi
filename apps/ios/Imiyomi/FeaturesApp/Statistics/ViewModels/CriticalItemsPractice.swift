import Foundation
import WaniKaniCore

/// A disposable quiz. Neither its queue nor its answers enter a saved study session.
struct CriticalItemsPractice {
    struct Question: Equatable {
        let subject: SubjectSnapshot
        let kind: AnswerChecker.QuestionKind
        let expected: String
        let misses: Int
        let percentage: Int

        var script: RomajiKanaConverter.KanaScript? {
            guard kind == .reading else { return nil }
            let type = subject.readings.first { $0.reading == expected }?.type
            return type?.lowercased() == "onyomi" ? .katakana : .hiragana
        }
    }

    static let roundSize = 10
    let candidates: [Question]
    private(set) var remaining: ArraySlice<Question> = []
    private(set) var questions: [Question] = []
    private(set) var index = 0
    private(set) var feedback = ExtraStudyViewModel.Feedback.none
    var answer = ""

    init(items: [ProgressSubjectItem], maximumLevel: Int) {
        var seen = Set<Int>()
        var result: [Question] = []
        for item in items {
            let subject = item.subject
            guard let misses = item.practiceMisses, let percentage = item.percentageCorrect,
                  subject.level > 0, subject.level <= maximumLevel,
                  let characters = subject.characters,
                  !characters.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  seen.insert(subject.id).inserted else { continue }

            // Only ask a side whose expected answer the checker can actually accept.
            if misses.meaning > 0, let expected = subject.acceptedMeanings.first(where: {
                AnswerChecker.evaluateMeaning($0, for: subject) == .correct
            }) {
                result.append(Question(subject: subject, kind: .meaning, expected: expected,
                                       misses: misses.meaning, percentage: percentage))
            }
            if misses.reading > 0, subject.object == "kanji" || subject.object == "vocabulary",
               let expected = subject.acceptedReadings.first(where: {
                   AnswerChecker.checkReading($0, for: subject)
               }) {
                result.append(Question(subject: subject, kind: .reading, expected: expected,
                                       misses: misses.reading, percentage: percentage))
            }
        }
        candidates = result
    }

    var current: Question? { questions.indices.contains(index) ? questions[index] : nil }
    var hasRepeatedMisses: Bool { candidates.contains { $0.misses >= 2 } }

    func eligible(includeSingleMisses: Bool) -> [Question] {
        includeSingleMisses || !hasRepeatedMisses ? candidates : candidates.filter { $0.misses >= 2 }
    }

    mutating func start(includeSingleMisses: Bool) {
        remaining = eligible(includeSingleMisses: includeSingleMisses)[...]
        nextRound()
    }

    mutating func nextRound() {
        questions = Array(remaining.prefix(Self.roundSize))
        remaining = remaining.dropFirst(questions.count)
        index = 0
        feedback = .none
        answer = ""
    }

    mutating func submit() {
        guard let current, feedback == .none,
              !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        feedback = .grade(answer, for: current.subject, questionKind: current.kind, expected: current.expected)
        if case .guidance = feedback { return }
        if let script = current.script {
            answer = RomajiKanaConverter.convert(answer, targetScript: script)
        }
    }

    mutating func advance() {
        guard current != nil, feedback != .none else { return }
        if feedback == .correct { index += 1 }
        feedback = .none
        answer = ""
    }
}
