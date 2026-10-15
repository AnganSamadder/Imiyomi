import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct SubjectReadingPitchPresentationTests {
    @Test func contour_twoMoraReading_centersDotsOverBothLabels() {
        let layout = PitchAccentContourLayout(moras: ["か", "じ"], cellWidth: 24)
        #expect(layout.width == 48)
        #expect(layout.centerX(at: 0) == 12)
        #expect(layout.centerX(at: 1) == 36)
    }

    @Test func contour_smallKanaSharesOneCellAndLongSoundsKeepTheirOwnCell() {
        #expect(PitchAccentContourLayout.moras(from: "きゃっと") == ["きゃ", "っ", "と"])
        #expect(PitchAccentContourLayout.moras(from: "コーヒー") == ["コ", "ー", "ヒ", "ー"])
    }

    @Test func contour_dictionaryAccentPositionPreservesInitialRiseAndDownstep() {
        // CJKI's isolated-word patterns: https://cjki.org/reference/japphonj.htm
        let layout = PitchAccentContourLayout(moras: ["か", "た", "ち"], cellWidth: 24)
        #expect((0..<3).map { layout.isHigh(at: $0, accent: 0) } == [false, true, true])
        #expect((0..<3).map { layout.isHigh(at: $0, accent: 1) } == [true, false, false])
        #expect((0..<3).map { layout.isHigh(at: $0, accent: 2) } == [false, true, false])
        #expect((0..<3).map { layout.isHigh(at: $0, accent: 3) } == [false, true, true])
    }

    @Test func relatedVocabulary_usesAcceptedReadingAboveTheWord() {
        let subject = SubjectSnapshot(
            id: 1, object: "vocabulary", characters: "身振り", slug: "body-language", level: 1,
            meanings: [], readings: [
                ReadingSnapshot(reading: "rejected", primary: true, acceptedAnswer: false),
                ReadingSnapshot(reading: "みぶり", primary: false, acceptedAnswer: true)
            ]
        )
        #expect(SubjectRelatedCardPresentation.vocabularyReading(for: subject) == "みぶり")
    }

    @Test(arguments: ["radical", "kanji", "kana_vocabulary"])
    func relatedNonVocabulary_doesNotAddAReadingAnnotation(object: String) {
        let subject = SubjectSnapshot(
            id: 1, object: object, characters: "身", slug: "body", level: 1,
            meanings: [], readings: [ReadingSnapshot(reading: "み", primary: true, acceptedAnswer: true)]
        )
        #expect(SubjectRelatedCardPresentation.vocabularyReading(for: subject) == nil)
    }

    @Test func relatedVocabulary_missingOrDuplicateReadingIsNotInvented() {
        for readings in [[], [ReadingSnapshot(reading: "", primary: true, acceptedAnswer: true)],
                         [ReadingSnapshot(reading: "かな", primary: true, acceptedAnswer: true)]] {
            let subject = SubjectSnapshot(
                id: 1, object: "vocabulary", characters: "かな", slug: "kana", level: 1,
                meanings: [], readings: readings
            )
            #expect(SubjectRelatedCardPresentation.vocabularyReading(for: subject) == nil)
        }
    }

    @Test func accents_missingEnrichment_doesNotInventPitch() {
        for reading in ["ぶ", "おく", "None"] {
            #expect(
                SubjectReadingPitchPresentation.accents(
                    for: reading, primaryReading: reading, patterns: []
                ) == [],
                "Reading: \(reading)"
            )
        }
    }

    @Test func accents_secondaryReading_doesNotReusePrimaryReadingPitch() {
        #expect(
            SubjectReadingPitchPresentation.accents(
                for: "や", primaryReading: "ぶ",
                patterns: [PitchPattern(pattern: "0", moraCount: 1)]
            ) == []
        )
        #expect(
            SubjectReadingPitchPresentation.accents(
                for: "ぶ", primaryReading: nil,
                patterns: [PitchPattern(pattern: "0", moraCount: 1)]
            ) == []
        )
    }

    @Test func accents_kanaEquivalentReading_preservesSuppliedPattern() {
        #expect(
            SubjectReadingPitchPresentation.accents(
                for: "キャット", primaryReading: "きゃっと",
                patterns: [PitchPattern(pattern: "1, 0, 3, 1", moraCount: 3)]
            ) == [1, 0, 3]
        )
        #expect(
            SubjectReadingPitchPresentation.accents(
                for: "ブ", primaryReading: "ぶ",
                patterns: [PitchPattern(pattern: "0", moraCount: 1)]
            ) == [0]
        )
    }

    @Test func accents_placeholderOrNonKanaReading_neverShowsContour() {
        for reading in ["None", "", "   ", "ぶA", "部", "ぶ・ぶ"] {
            #expect(
                SubjectReadingPitchPresentation.accents(
                    for: reading, primaryReading: reading,
                    patterns: [PitchPattern(pattern: "0", moraCount: max(reading.count, 1))]
                ) == [],
                "Reading: \(reading)"
            )
        }
    }

    @Test func accents_invalidPatternData_filtersWithoutSubstitution() {
        #expect(
            SubjectReadingPitchPresentation.accents(
                for: "おく", primaryReading: "おく",
                patterns: [
                    PitchPattern(pattern: "1", moraCount: 3),
                    PitchPattern(pattern: "-1, 3, invalid", moraCount: 2)
                ]
            ) == []
        )
        #expect(
            SubjectReadingPitchPresentation.accents(
                for: "おく", primaryReading: "おく",
                patterns: [PitchPattern(pattern: "-1, 2, invalid, 0, 3, 2", moraCount: 2)]
            ) == [2, 0]
        )
    }
}
