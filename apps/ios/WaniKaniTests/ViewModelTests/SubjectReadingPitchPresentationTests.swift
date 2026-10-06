import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct SubjectReadingPitchPresentationTests {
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
