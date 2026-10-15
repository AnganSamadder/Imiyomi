import Testing
import WaniKaniCore

struct AnswerCheckerContractTests {
    @Test func blockedSynonymDoesNotBecomeConvertedMeaningGuidance() {
        let subject = SubjectSnapshot(
            id: 1, object: "vocabulary", characters: "杯", slug: "cup", level: 1,
            meanings: [MeaningSnapshot(meaning: "Cup", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "はい", primary: true, acceptedAnswer: true)],
            auxiliaryMeanings: [AuxiliaryMeaning(meaning: "Sake", type: "blacklist")]
        )
        #expect(AnswerChecker.evaluate("さけ", for: subject, questionKind: .reading, userSynonyms: ["Sake"]) == .incorrect)
    }

    @Test(arguments: ["north west", "north-west", "northwset", "northwes", "nortwest"])
    func meaningTyposAndSpacingAreAccepted(answer: String) {
        #expect(AnswerChecker.checkMeaning(answer, for: northwest))
    }

    @Test(arguments: [
        ("cat", "bat", false), ("room", "rom", false), ("room", "roam", true),
        ("famous", "famuos", true), ("northwest", "south east", false),
        ("100 days", "10 days", false), ("100 days", "100 day", true),
        ("one's mother", "ones mother", true), ("northwest", "northwestzzzz", false)
    ])
    func meaningToleranceMatchesWebsiteBoundaries(accepted: String, input: String, correct: Bool) {
        let subject = SubjectSnapshot(
            id: 1, object: "vocabulary", characters: nil, slug: "fixture", level: 1,
            meanings: [MeaningSnapshot(meaning: accepted, primary: true, acceptedAnswer: true)], readings: []
        )
        #expect(AnswerChecker.checkMeaning(input, for: subject) == correct)
    }

    @Test func blockedMeaningCannotBeForgivenOrOverriddenByASynonym() {
        let subject = SubjectSnapshot(
            id: 1, object: "vocabulary", characters: "建築家", slug: "architect", level: 1,
            meanings: [MeaningSnapshot(meaning: "Architect", primary: true, acceptedAnswer: true)], readings: [],
            auxiliaryMeanings: [AuxiliaryMeaning(meaning: "Architecture", type: "blacklist")]
        )
        #expect(AnswerChecker.evaluateMeaning("architecture", for: subject, userSynonyms: ["Architecture"]) == .blacklistedMeaning)
        #expect(AnswerChecker.checkMeaning("architcet", for: subject))
        #expect(AnswerChecker.checkMeaning("north wes", for: northwest, userSynonyms: ["North West"]))
    }

    private var northwest: SubjectSnapshot {
        SubjectSnapshot(
            id: 1, object: "vocabulary", characters: "北西", slug: "northwest", level: 1,
            meanings: [MeaningSnapshot(meaning: "Northwest", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "ほくせい", primary: true, acceptedAnswer: true)],
            auxiliaryMeanings: [AuxiliaryMeaning(meaning: "NW", type: "whitelist")]
        )
    }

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
        (AnswerChecker.Evaluation.correct, true, false, false),
        (.whitelistedMeaning, true, false, false), (.userSynonym, true, false, false),
        (.meaningWithTypo, true, false, false),
        (.blacklistedMeaning, false, false, false), (.incorrect, false, false, false),
        (.smallKanaMismatch, false, false, true), (.verbPrefixMissing, false, false, true),
        (.alternateKanjiReading, false, false, true),
        (.meaningEnteredForReading, false, true, true), (.readingEnteredForMeaning, false, true, true)
    ])
    func outcomeFlagsPreserveGradingAndCorrectionRules(
        evaluation: AnswerChecker.Evaluation, correct: Bool, correction: Bool, nonGraded: Bool
    ) {
        #expect(evaluation.isCorrect == correct)
        #expect(evaluation.requiresQuestionKindCorrection == correction)
        #expect(evaluation.requiresNonGradedRetry == nonGraded)
    }

    @Test(arguments: ["ところ", "トコロ", "tokoro"])
    func knownAlternateKanjiReadingRequiresRetryWithoutBeingAccepted(answer: String) {
        let subject = SubjectSnapshot(
            id: 151, object: "kanji", characters: "所", slug: "place", level: 3,
            meanings: [MeaningSnapshot(meaning: "Place", primary: true, acceptedAnswer: true)],
            readings: [
                ReadingSnapshot(reading: "しょ", primary: true, acceptedAnswer: true, type: "onyomi"),
                ReadingSnapshot(reading: "ところ", primary: false, acceptedAnswer: false, type: "kunyomi")
            ]
        )
        let result = AnswerChecker.evaluate(answer, for: subject, questionKind: .reading)
        #expect(result == .alternateKanjiReading)
        #expect(result.requiresNonGradedRetry)
        #expect(!result.isCorrect)
        #expect(AnswerChecker.evaluateReading("しょ", for: subject) == .correct)
        #expect(AnswerChecker.evaluateReading("とこる", for: subject) == .incorrect)
    }
}
