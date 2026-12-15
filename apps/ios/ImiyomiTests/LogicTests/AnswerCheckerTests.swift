import XCTest
import Testing
import WaniKaniCore

final class AnswerCheckerTests: XCTestCase {
    func test_evaluateReading_whenOneOfSeveralAcceptedReadingsIsEntered_returnsCorrect() {
        let subject = makeSubject(
            readings: [
                ReadingSnapshot(reading: "たい", primary: true, acceptedAnswer: true, type: "onyomi"),
                ReadingSnapshot(reading: "だい", primary: false, acceptedAnswer: true, type: "onyomi")
            ]
        )

        XCTAssertEqual(AnswerChecker.evaluateReading("だい", for: subject), .correct)
    }

    func test_evaluateReading_whenLargeKanaReplacesAcceptedSmallKana_returnsSmallKanaMismatch() {
        let subject = makeSubject(
            readings: [
                ReadingSnapshot(reading: "じゅう", primary: true, acceptedAnswer: true, type: "onyomi")
            ]
        )

        XCTAssertEqual(AnswerChecker.evaluateReading("じゆう", for: subject), .smallKanaMismatch)
    }

    func test_evaluateMeaning_whenVerbAnswerOmitsToPrefix_returnsVerbPrefixMissing() {
        let subject = makeSubject(
            meanings: [MeaningSnapshot(meaning: "To Enter", primary: true, acceptedAnswer: true)],
            partsOfSpeech: ["godan verb", "intransitive verb"]
        )

        XCTAssertEqual(AnswerChecker.evaluateMeaning("enter", for: subject), .verbPrefixMissing)
    }

    func test_evaluateMeaning_whenAcceptedAlternativeIsEntered_returnsCorrect() {
        let subject = makeSubject(
            meanings: [
                MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true),
                MeaningSnapshot(meaning: "Educational Institution", primary: false, acceptedAnswer: true)
            ]
        )

        XCTAssertEqual(AnswerChecker.evaluateMeaning("educational institution", for: subject), .correct)
    }

    func test_evaluate_whenReadingPromptReceivesNormalizedMeaning_returnsMeaningEnteredForReading() {
        let subject = makeSubject(
            meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)]
        )

        XCTAssertEqual(
            AnswerChecker.evaluate("  ROOM,.  ", for: subject, questionKind: .reading),
            .meaningEnteredForReading
        )
        XCTAssertEqual(
            AnswerChecker.evaluate(
                RomajiKanaConverter.convert("room", targetScript: .hiragana),
                for: subject,
                questionKind: .reading
            ),
            .meaningEnteredForReading
        )
    }

    func test_evaluate_whenReadingPromptConvertsUserSynonym_returnsMeaningEnteredForReading() {
        let subject = makeSubject(
            meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)]
        )

        XCTAssertEqual(
            AnswerChecker.evaluate(
                RomajiKanaConverter.convert("lodging", targetScript: .katakana),
                for: subject,
                questionKind: .reading,
                userSynonyms: ["Lodging"]
            ),
            .meaningEnteredForReading
        )
    }

    func test_evaluate_whenReadingFieldPreservesAmbiguousNPerKeystroke_returnsMeaningEnteredForReading() {
        let subject = makeSubject(
            meanings: [MeaningSnapshot(meaning: "Name", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "なまえ", primary: true, acceptedAnswer: true)]
        )
        let displayedAnswer = simulateReadingFieldEntry("name", targetScript: .hiragana)

        XCTAssertEqual(displayedAnswer, "なめ")
        XCTAssertEqual(
            AnswerChecker.evaluate(displayedAnswer, for: subject, questionKind: .reading),
            .meaningEnteredForReading
        )
    }

    func test_evaluate_whenReadingFieldPreservesAmbiguousNUserSynonym_returnsMeaningEnteredForReading() {
        let subject = makeSubject(
            meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)]
        )
        let displayedAnswer = simulateReadingFieldEntry("nine", targetScript: .katakana)

        XCTAssertEqual(displayedAnswer, "ニネ")
        XCTAssertEqual(
            AnswerChecker.evaluate(
                displayedAnswer,
                for: subject,
                questionKind: .reading,
                userSynonyms: ["Nine"]
            ),
            .meaningEnteredForReading
        )
    }

    func test_evaluate_whenMeaningPromptReceivesRomajiReading_returnsReadingEnteredForMeaning() {
        let subject = makeSubject(
            meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)]
        )

        XCTAssertEqual(
            AnswerChecker.evaluate("heya", for: subject, questionKind: .meaning),
            .readingEnteredForMeaning
        )
    }

    func test_evaluate_whenAnswerBelongsToBothDomains_prioritizesCurrentQuestionKind() {
        let subject = makeSubject(
            meanings: [MeaningSnapshot(meaning: "へや", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)]
        )

        XCTAssertEqual(AnswerChecker.evaluate("へや", for: subject, questionKind: .meaning), .correct)
        XCTAssertEqual(AnswerChecker.evaluate("へや", for: subject, questionKind: .reading), .correct)
    }

    func test_evaluate_whenAnswerBelongsToNeitherDomain_returnsIncorrect() {
        let subject = makeSubject(
            meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)]
        )

        XCTAssertEqual(AnswerChecker.evaluate("kitchen", for: subject, questionKind: .meaning), .incorrect)
        XCTAssertEqual(AnswerChecker.evaluate("だいどころ", for: subject, questionKind: .reading), .incorrect)
    }

    private func makeSubject(
        meanings: [MeaningSnapshot] = [
            MeaningSnapshot(meaning: "Freedom", primary: true, acceptedAnswer: true)
        ],
        readings: [ReadingSnapshot] = [],
        partsOfSpeech: [String] = []
    ) -> SubjectSnapshot {
        SubjectSnapshot(
            id: 1,
            object: readings.isEmpty ? "radical" : "vocabulary",
            characters: readings.isEmpty ? "入" : "自由",
            slug: "fixture",
            level: 1,
            meanings: meanings,
            readings: readings,
            partsOfSpeech: partsOfSpeech
        )
    }

    private func simulateReadingFieldEntry(
        _ rawInput: String,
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
}

struct AnswerCheckerAuxiliaryMeaningTests {
    private let subject = SubjectSnapshot(
        id: 4_038,
        object: "vocabulary",
        characters: "部屋",
        slug: "room",
        level: 9,
        meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
        readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)],
        auxiliaryMeanings: [
            AuxiliaryMeaning(meaning: "Chamber", type: "whitelist"),
            AuxiliaryMeaning(meaning: "Space", type: "blacklist"),
            AuxiliaryMeaning(meaning: "Area", type: "unrecognized")
        ]
    )

    @Test("Meaning evaluation preserves the source of each accepted answer")
    func acceptedMeaningSourcesRemainDistinct() {
        #expect(AnswerChecker.evaluateMeaning(" room,. ", for: subject) == .correct)
        #expect(AnswerChecker.evaluateMeaning(" chamber,. ", for: subject) == .whitelistedMeaning)
        #expect(
            AnswerChecker.evaluateMeaning(
                " den,. ",
                for: subject,
                userSynonyms: ["Den"]
            ) == .userSynonym
        )
        #expect(AnswerChecker.checkMeaning("Chamber", for: subject))
        #expect(AnswerChecker.checkMeaning("Den", for: subject, userSynonyms: ["Den"]))
    }

    @Test("Blacklisted meanings are typed incorrect attempts and unknown types fail closed")
    func blacklistGradesIncorrectAndUnknownTypeIsIncorrect() {
        let blacklistEvaluation = AnswerChecker.evaluateMeaning(" space,. ", for: subject)

        #expect(blacklistEvaluation == .blacklistedMeaning)
        #expect(blacklistEvaluation.isCorrect == false)
        #expect(blacklistEvaluation.requiresNonGradedRetry == false)
        #expect(AnswerChecker.evaluateMeaning("area", for: subject) == .incorrect)
        #expect(AnswerChecker.checkMeaning("Space", for: subject) == false)
        #expect(AnswerChecker.checkMeaning("Area", for: subject) == false)
    }

    @Test("Blocked meanings outrank server meanings, whitelists, and user synonyms")
    func duplicateMeaningsUseDeterministicPrecedence() {
        let collisions = SubjectSnapshot(
            id: 4_039,
            object: "vocabulary",
            characters: "部屋",
            slug: "room",
            level: 9,
            meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)],
            auxiliaryMeanings: [
                AuxiliaryMeaning(meaning: "Room", type: "whitelist"),
                AuxiliaryMeaning(meaning: "Room", type: "blacklist"),
                AuxiliaryMeaning(meaning: "Chamber", type: "whitelist"),
                AuxiliaryMeaning(meaning: "Chamber", type: "blacklist"),
                AuxiliaryMeaning(meaning: "Den", type: "blacklist")
            ]
        )

        #expect(
            AnswerChecker.evaluateMeaning(
                "Room",
                for: collisions,
                userSynonyms: ["Room"]
            ) == .blacklistedMeaning
        )
        #expect(
            AnswerChecker.evaluateMeaning(
                "Chamber",
                for: collisions,
                userSynonyms: ["Chamber"]
            ) == .blacklistedMeaning
        )
        #expect(
            AnswerChecker.evaluateMeaning(
                "Den",
                for: collisions,
                userSynonyms: ["Den"]
            ) == .blacklistedMeaning
        )
    }

    @Test("Accepted auxiliary meanings retain complementary-question correction semantics")
    func whitelistedMeaningOnReadingPromptRequestsQuestionKindCorrection() {
        #expect(
            AnswerChecker.evaluate(
                "Chamber",
                for: subject,
                questionKind: .reading
            ) == .meaningEnteredForReading
        )
    }
}
