import Foundation
import XCTest
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
final class ExtraStudyDisplayValueTests: XCTestCase {
    func test_extraStudySubjectPresentation_groupsAcceptedAndRejectedAnswersWithoutBroadeningUnknownAuxiliaryTypes() {
        let subject = SubjectSnapshot(
            id: 116,
            object: "kana_vocabulary",
            characters: "かな",
            slug: "kana",
            level: 3,
            meanings: [
                MeaningSnapshot(meaning: "Kana", primary: true, acceptedAnswer: true),
                MeaningSnapshot(meaning: "Syllabary", primary: false, acceptedAnswer: true),
                MeaningSnapshot(meaning: "Letters", primary: false, acceptedAnswer: false)
            ],
            readings: [
                ReadingSnapshot(reading: "かな", primary: true, acceptedAnswer: true),
                ReadingSnapshot(reading: "かんな", primary: false, acceptedAnswer: true),
                ReadingSnapshot(reading: "かに", primary: false, acceptedAnswer: false)
            ],
            meaningMnemonic: "Remember the kana.",
            readingMnemonic: "Read it as かな.",
            auxiliaryMeanings: [
                AuxiliaryMeaning(meaning: "Japanese Syllabary", type: "whitelist"),
                AuxiliaryMeaning(meaning: "Alphabet", type: "blacklist"),
                AuxiliaryMeaning(meaning: "Case Variant", type: "Whitelist"),
                AuxiliaryMeaning(meaning: "Future Server Value", type: "unrecognized")
            ],
            contextSentences: [ContextSentence(en: "I study kana.", ja: "かなを勉強する。")],
            partsOfSpeech: ["noun"]
        )

        let presentation = ExtraStudySubjectPresentation(subject: subject)

        XCTAssertEqual(presentation.subjectTypeLabel, "Kana Vocabulary")
        XCTAssertEqual(presentation.levelText, "Level 3")
        XCTAssertEqual(presentation.primaryMeaning, "Kana")
        XCTAssertEqual(
            presentation.acceptedAlternativeMeanings,
            ["Syllabary", "Japanese Syllabary"]
        )
        XCTAssertEqual(presentation.notAcceptedMeanings, ["Letters", "Alphabet"])
        XCTAssertEqual(presentation.primaryReading?.text, "かな")
        XCTAssertEqual(presentation.acceptedAlternativeReadings.map(\.text), ["かんな"])
        XCTAssertEqual(presentation.notAcceptedReadings.map(\.text), ["かに"])
        XCTAssertFalse(
            presentation.acceptedAlternativeMeanings.contains("Future Server Value"),
            "Unknown auxiliary types must fail closed instead of becoming accepted answers."
        )
        XCTAssertFalse(presentation.notAcceptedMeanings.contains("Future Server Value"))
        XCTAssertFalse(presentation.acceptedAlternativeMeanings.contains("Case Variant"))
        XCTAssertFalse(presentation.notAcceptedMeanings.contains("Case Variant"))
        XCTAssertTrue(presentation.hasStudyContent)
    }

    func test_extraStudyPronunciationPresentation_deduplicatesVoicesAndRejectsUnsupportedURLs() {
        let actorOne = AudioMetadata(
            gender: "female",
            sourceID: 1,
            pronunciation: "かな",
            voiceActorID: 11,
            voiceActorName: "Actor One",
            voiceDescription: "Fixture voice"
        )
        let actorTwo = AudioMetadata(
            gender: "male",
            sourceID: 2,
            pronunciation: "かな",
            voiceActorID: 12,
            voiceActorName: "Actor Two",
            voiceDescription: "Fixture voice"
        )
        let actorThree = AudioMetadata(
            gender: "female",
            sourceID: 3,
            pronunciation: "かな",
            voiceActorID: 13,
            voiceActorName: "Actor Three",
            voiceDescription: "Fixture voice"
        )
        let presentations = ExtraStudyPronunciationPresentation.playable(
            from: [
                PronunciationAudio(
                    url: "https://cdn.example.invalid/actor-one.ogg",
                    contentType: "audio/ogg",
                    metadata: actorOne
                ),
                PronunciationAudio(
                    url: "https://cdn.example.invalid/actor-one.mp3",
                    contentType: "audio/mpeg",
                    metadata: actorOne
                ),
                PronunciationAudio(
                    url: "http://cdn.example.invalid/actor-two.mp3",
                    contentType: "audio/mpeg",
                    metadata: actorTwo
                ),
                PronunciationAudio(
                    url: "https://cdn.example.invalid/actor-two.wav",
                    contentType: "audio/wav",
                    metadata: actorTwo
                ),
                PronunciationAudio(
                    url: "file:///tmp/actor-three.wav",
                    contentType: "audio/wav",
                    metadata: actorThree
                ),
                PronunciationAudio(
                    url: "custom-audio://actor-four",
                    contentType: "audio/mpeg"
                ),
                PronunciationAudio(
                    url: "relative/audio.mp3",
                    contentType: "audio/mpeg"
                ),
                PronunciationAudio(
                    url: "https://user:password@cdn.example.invalid/credential.mp3",
                    contentType: "audio/mpeg"
                )
            ]
        )

        XCTAssertEqual(
            presentations.map(\.url.absoluteString),
            [
                "https://cdn.example.invalid/actor-one.mp3",
                "https://cdn.example.invalid/actor-two.wav",
                "file:///tmp/actor-three.wav"
            ]
        )
    }
}

@MainActor
private struct ExtraStudyDisplayMeaningPrecedenceTests {
    @Test("Accepted meanings are never also presented as alternatives or rejected answers")
    func acceptedMeaningPrecedenceKeepsAnswerGroupsConsistent() {
        let subject = SubjectSnapshot(
            id: 4_103,
            object: "vocabulary",
            characters: "部屋",
            slug: "room",
            level: 9,
            meanings: [
                MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true),
                MeaningSnapshot(meaning: " room. ", primary: false, acceptedAnswer: true),
                MeaningSnapshot(meaning: "Lodging", primary: false, acceptedAnswer: true),
                MeaningSnapshot(meaning: "ROOM,", primary: false, acceptedAnswer: false),
                MeaningSnapshot(meaning: "House", primary: false, acceptedAnswer: false)
            ],
            readings: [
                ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)
            ],
            auxiliaryMeanings: [
                AuxiliaryMeaning(meaning: "room,", type: "whitelist"),
                AuxiliaryMeaning(meaning: "Chamber", type: "whitelist"),
                AuxiliaryMeaning(meaning: "LODGING.", type: "blacklist"),
                AuxiliaryMeaning(meaning: "house", type: "blacklist")
            ]
        )

        let presentation = ExtraStudySubjectPresentation(subject: subject)

        #expect(presentation.primaryMeaning == "Room")
        #expect(presentation.acceptedAlternativeMeanings == ["Lodging", "Chamber"])
        #expect(presentation.notAcceptedMeanings == ["House"])
    }
}
