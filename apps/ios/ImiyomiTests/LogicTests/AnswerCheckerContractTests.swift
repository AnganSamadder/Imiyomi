import Testing
import WaniKaniCore

struct AnswerCheckerContractTests {
    @Test(arguments: ["cおvえr", "へやr", "へやｒ", "へや1", "床", "へや。"])
    func nonKanaReadingRequiresRetryInsteadOfAnIncorrectAttempt(answer: String) {
        let result = AnswerChecker.evaluate(answer, for: northwest, questionKind: .reading)
        #expect(result.requiresNonGradedRetry)
        #expect(result.isCorrect == false)
    }

    @Test func readingValidationKeepsRomajiTerminalNAndKanaErrorsDistinct() {
        #expect(AnswerChecker.evaluateReading("hokusei", for: northwest) == .correct)
        #expect(AnswerChecker.evaluateReading("ホクセイ", for: northwest) == .correct)
        #expect(AnswerChecker.evaluateReading("ほくせい", for: northwest) == .correct)
        #expect(AnswerChecker.evaluateReading("ほこせい", for: northwest) == .incorrect)
        #expect(AnswerChecker.evaluateReading("ほく せい", for: northwest) == .correct)
        let book = SubjectSnapshot(
            id: 2, object: "vocabulary", characters: "本", slug: "book", level: 1,
            meanings: [], readings: [ReadingSnapshot(reading: "ほん", primary: true, acceptedAnswer: true)]
        )
        #expect(AnswerChecker.evaluateReading("hon", for: book) == .correct)
    }

    @Test(arguments: ["north west", "north-west", "northwset", "northwes", "nortwest"])
    func meaningTyposAndSpacingAreAccepted(answer: String) {
        #expect(AnswerChecker.checkMeaning(answer, for: northwest))
    }

    @Test(arguments: [
        ("cat", "bat", false), ("room", "rom", false), ("room", "roam", true),
        ("famous", "famuos", true), ("forest", "forrest", true), ("northwest", "south east", false),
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

    @Test func meaningToleranceDoesNotAcceptLessThanForNoLessThan() {
        let subject = SubjectSnapshot(
            id: 1, object: "vocabulary", characters: "以上", slug: "above", level: 1,
            meanings: [
                MeaningSnapshot(meaning: "No Less Than", primary: true, acceptedAnswer: true),
                MeaningSnapshot(meaning: "Or More", primary: false, acceptedAnswer: true)
            ], readings: []
        )

        #expect(AnswerChecker.evaluateMeaning("less than", for: subject) == .incorrect)
        #expect(AnswerChecker.evaluateMeaning("no less than", for: subject) == .correct)
        #expect(AnswerChecker.evaluateMeaning("or more", for: subject) == .correct)
    }

    @Test(arguments: [
        ("no less than", "less than"), ("not more than", "no more than"),
        ("not allowed", "now allowed"), ("no entry", "not entry"),
        ("never return", "ever return"), ("neither side", "either side"),
        ("without permission", "with permission"),
        ("can't accept", "can accept"), ("cannot accept", "can accept"),
        ("isn't allowed", "is allowed"), ("don't enter", "do enter"),
        ("doesn’t matter", "does matter"),
        ("at a minimum", "at a maximum"), ("at least that much", "at most that much"),
        ("less than expected", "more than expected"), ("fewer than expected", "greater than expected")
    ])
    func meaningTolerancePreservesNegationAndComparativeTokens(accepted: String, input: String) {
        func subject(meaning: String) -> SubjectSnapshot {
            SubjectSnapshot(
                id: 1, object: "vocabulary", characters: nil, slug: "fixture", level: 1,
                meanings: [MeaningSnapshot(meaning: meaning, primary: true, acceptedAnswer: true)], readings: []
            )
        }
        #expect(AnswerChecker.evaluateMeaning(input, for: subject(meaning: accepted)) == .incorrect)
        #expect(AnswerChecker.evaluateMeaning(accepted, for: subject(meaning: input)) == .incorrect)
    }

    @Test(arguments: [
        ("no less than", "no less thna"), ("not allowed", "not alowed"),
        ("don't enter", "dont entter"), ("can't accept", "can’t accpet"),
        ("notebook", "notebok"), ("nobody", "nobdy"), ("norway", "norwy"),
        ("morel", "morrel"), ("northwest", "north west"), ("forest", "forrest")
    ])
    func meaningTokenGuardKeepsOrdinaryTypos(accepted: String, input: String) {
        let subject = SubjectSnapshot(
            id: 1, object: "vocabulary", characters: nil, slug: "fixture", level: 1,
            meanings: [MeaningSnapshot(meaning: accepted, primary: true, acceptedAnswer: true)], readings: []
        )
        #expect(AnswerChecker.evaluateMeaning(input, for: subject) == .meaningWithTypo)
    }

    @Test func meaningTokenGuardDoesNotOverrideExplicitAcceptedAnswersOrBlacklist() {
        let subject = SubjectSnapshot(
            id: 1, object: "vocabulary", characters: "以上", slug: "above", level: 1,
            meanings: [MeaningSnapshot(meaning: "No Less Than", primary: true, acceptedAnswer: true)], readings: [],
            auxiliaryMeanings: [
                AuxiliaryMeaning(meaning: "Less Than", type: "whitelist"),
                AuxiliaryMeaning(meaning: "Not More Than", type: "blacklist")
            ]
        )
        #expect(AnswerChecker.evaluateMeaning("less than", for: subject) == .whitelistedMeaning)
        #expect(AnswerChecker.evaluateMeaning("at most", for: subject, userSynonyms: ["At Most"]) == .userSynonym)
        #expect(AnswerChecker.evaluateMeaning("not more than", for: subject, userSynonyms: ["Not More Than"]) == .blacklistedMeaning)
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
        #expect(AnswerChecker.evaluate("Space", for: subject, questionKind: .reading) == .invalidReadingCharacters)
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
        (.invalidReadingCharacters, false, false, true),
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

struct ExtraStudyAnswerCheckerTests {
    @Test func onlyExactRejectedMeaningsGivePracticeReadingHints() {
        let subject = SubjectSnapshot(
            id: 1, object: "vocabulary", characters: "部屋", slug: "room", level: 1,
            meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)],
            auxiliaryMeanings: [
                AuxiliaryMeaning(meaning: "Chamber", type: "whitelist"),
                AuxiliaryMeaning(meaning: "House", type: "blacklist"),
                AuxiliaryMeaning(meaning: "Home", type: "Blacklist")
            ]
        )
        func practice(_ answer: String, _ kind: AnswerChecker.QuestionKind) -> AnswerChecker.Evaluation {
            AnswerChecker.evaluateExtraStudy(answer, for: subject, questionKind: kind)
        }
        #expect(AnswerChecker.evaluate("House", for: subject, questionKind: .reading) == .incorrect)
        #expect(practice("House", .meaning) == .blacklistedMeaning)
        #expect(practice("Chamber", .meaning) == .whitelistedMeaning)
        for answer in ["House", "  hOuSe,. ", "ほうせ", "ホウセ", "Chamber", "Room"] {
            #expect(practice(answer, .reading) == .meaningEnteredForReading)
        }
        for answer in ["Housa", "ほうさ", "Home"] {
            #expect(practice(answer, .reading) == .incorrect)
        }
        #expect(practice("House1", .reading) == .invalidReadingCharacters)
    }

    @Test func readingMatchesAndSpecificCorrectionsOutrankPracticeHints() {
        let subject = SubjectSnapshot(
            id: 2, object: "kanji", characters: "所", slug: "place", level: 3,
            meanings: [MeaningSnapshot(meaning: "Place", primary: true, acceptedAnswer: true)],
            readings: [
                ReadingSnapshot(reading: "しょ", primary: true, acceptedAnswer: true),
                ReadingSnapshot(reading: "ところ", primary: false, acceptedAnswer: false)
            ],
            auxiliaryMeanings: ["sho", "shiyo", "tokoro"].map { AuxiliaryMeaning(meaning: $0, type: "blacklist") }
        )
        #expect(AnswerChecker.evaluateExtraStudy("sho", for: subject, questionKind: .reading) == .correct)
        #expect(AnswerChecker.evaluateExtraStudy("shiyo", for: subject, questionKind: .reading) == .smallKanaMismatch)
        #expect(AnswerChecker.evaluateExtraStudy("tokoro", for: subject, questionKind: .reading) == .alternateKanjiReading)
    }
}

struct VocabularyKanjiReadingContractTests {
    @Test(arguments: ["こく", "コク", "koku"])
    func knownReadingOfIdenticalKanjiWarnsWithoutAcceptingIt(answer: String) {
        let result = AnswerChecker.evaluateReading(answer, for: vocabulary(), relatedKanji: [kanji()])
        #expect(result == .alternateKanjiReading)
        #expect(result.requiresNonGradedRetry)
        #expect(result.isCorrect == false)
        #expect(AnswerChecker.evaluateReading("くに", for: vocabulary(), relatedKanji: [kanji()]) == .correct)
    }

    @Test(arguments: ["こ", "こっく", "がいこく", "くん"])
    func unknownKanaIsStillIncorrect(answer: String) {
        #expect(AnswerChecker.evaluateReading(answer, for: vocabulary(), relatedKanji: [kanji()]) == .incorrect)
    }

    @Test(arguments: ["中国", "国々", "お国", "国る"])
    func compoundAndAffixedWordsDoNotUseAnIsolatedComponentReading(characters: String) {
        #expect(AnswerChecker.vocabularyReadingComponentID(for: vocabulary(characters: characters)) == nil)
        #expect(AnswerChecker.evaluateReading(
            "こく", for: vocabulary(characters: characters), relatedKanji: [kanji()]
        ) == .incorrect)
    }

    @Test
    func missingOrMismatchedMetadataCannotInventAKnownReading() {
        for context in [[], [kanji(id: 502)], [kanji(characters: "日")], [kanji(object: "vocabulary")],
                        [kanji(reading: "koku")], [kanji(reading: "こく.")], [kanji(reading: "")]] {
            #expect(AnswerChecker.evaluateReading("こく", for: vocabulary(), relatedKanji: context) == .incorrect)
        }
        #expect(AnswerChecker.evaluateReading("こく", for: vocabulary()) == .incorrect)
        #expect(AnswerChecker.evaluateReading(
            "こく", for: vocabulary(components: []), relatedKanji: [kanji()]
        ) == .incorrect)
        #expect(AnswerChecker.evaluateReading(
            "こく", for: vocabulary(acceptsReading: false), relatedKanji: [kanji()]
        ) == .incorrect)
    }

    private func vocabulary(
        characters: String = "国", components: [Int] = [501], acceptsReading: Bool = true
    ) -> SubjectSnapshot {
        SubjectSnapshot(
            id: 151, object: "vocabulary", characters: characters, slug: "country", level: 6,
            meanings: [], readings: [ReadingSnapshot(reading: "くに", primary: true, acceptedAnswer: acceptsReading)],
            componentSubjectIDs: components
        )
    }

    private func kanji(
        id: Int = 501, characters: String = "国", object: String = "kanji", reading: String = "こく"
    ) -> SubjectSnapshot {
        SubjectSnapshot(
            id: id, object: object, characters: characters, slug: "country-kanji", level: 6,
            meanings: [], readings: [ReadingSnapshot(reading: reading, primary: true, acceptedAnswer: true, type: "onyomi")]
        )
    }
}
