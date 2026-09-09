import Testing
import WaniKaniCore

struct AnswerCheckerContractTests {
    @Test func rejectedPrimaryAnswersDoNotOverrideAcceptedAlternatives() {
        let subject = SubjectSnapshot(
            id: 1, object: "vocabulary", characters: "部屋", slug: "room", level: 9,
            meanings: [
                MeaningSnapshot(meaning: "Space", primary: true, acceptedAnswer: false),
                MeaningSnapshot(meaning: "Room", primary: false, acceptedAnswer: true)
            ], readings: [
                ReadingSnapshot(reading: "ま", primary: true, acceptedAnswer: false),
                ReadingSnapshot(reading: "へや", primary: false, acceptedAnswer: true)
            ]
        )
        #expect(AnswerChecker.evaluateMeaning("Space", for: subject) == .incorrect)
        #expect(AnswerChecker.evaluateMeaning("Room", for: subject) == .correct)
        #expect(AnswerChecker.evaluateReading("ま", for: subject) == .incorrect)
        #expect(AnswerChecker.evaluateReading("へや", for: subject) == .correct)
        #expect(AnswerChecker.evaluate("Space", for: subject, questionKind: .reading) == .incorrect)
        #expect(AnswerChecker.evaluate("ま", for: subject, questionKind: .meaning) == .incorrect)
    }

    @Test(arguments: ["", " \n\t", ",."])
    func blankInputDoesNotMatchEmptyAcceptedAnswer(input: String) {
        #expect(AnswerChecker.checkAnswer(input, against: ["", " \n"]) == false)
    }

    @Test func publicRomajiAliasUsesTheSameReadingEvaluation() {
        let subject = SubjectSnapshot(
            id: 2, object: "vocabulary", characters: "村人", slug: "villager", level: 1,
            meanings: [], readings: [ReadingSnapshot(reading: "むらびと", primary: true, acceptedAnswer: true)]
        )
        #expect(AnswerChecker.checkReadingWithRomaji("murabito", for: subject))
        #expect(AnswerChecker.checkReadingWithRomaji("school", for: subject) == false)
    }

    @Test(arguments: [
        (AnswerChecker.Evaluation.correct, true, false),
        (.whitelistedMeaning, true, false), (.userSynonym, true, false),
        (.blacklistedMeaning, false, false), (.incorrect, false, false),
        (.smallKanaMismatch, false, false), (.verbPrefixMissing, false, false),
        (.meaningEnteredForReading, false, true), (.readingEnteredForMeaning, false, true)
    ])
    func outcomeFlagsPreserveGradingAndCorrectionRules(
        evaluation: AnswerChecker.Evaluation, correct: Bool, correction: Bool
    ) {
        #expect(evaluation.isCorrect == correct)
        #expect(evaluation.requiresQuestionKindCorrection == correction)
        #expect(evaluation.requiresNonGradedRetry == correction)
    }
}
