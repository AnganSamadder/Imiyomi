import Testing
import WaniKaniCore
@testable import WaniKani

struct StudyContentPresentationTests {
    @Test func untypedVocabularyDoesNotInventAReadingCategory() throws {
        let reading = ReadingSnapshot(reading: "こうがくしゃ", primary: true, acceptedAnswer: true)
        let group = try #require(StudyReadingGroup.make(from: [reading]).first)
        #expect(group.title == nil)
        #expect(group.readings.count == 1)
        #expect(group.readings.first?.statusLabel == nil)
        #expect(group.readings.first?.reading == reading)
    }

    @Test func alternativesKeepTheirActualAcceptanceAndPrimaryFlags() throws {
        let readings = [
            ReadingSnapshot(reading: "あ", primary: true, acceptedAnswer: true),
            ReadingSnapshot(reading: "い", primary: false, acceptedAnswer: true),
            ReadingSnapshot(reading: "う", primary: false, acceptedAnswer: false)
        ]
        let group = try #require(StudyReadingGroup.make(from: readings).first)
        #expect(group.title == nil)
        #expect(group.readings.map(\.reading) == readings)
        #expect(group.readings.map(\.statusIdentifier) == ["primary", "accepted", "rejected"])
        #expect(Set(group.readings.compactMap(\.statusLabel)).count == 3)
    }

    @Test func kanjiGroupsRetainNanoriAndShareTypeHeadings() {
        let readings = [
            ReadingSnapshot(reading: "せい", primary: true, acceptedAnswer: true, type: "onyomi"),
            ReadingSnapshot(reading: "しょう", primary: false, acceptedAnswer: true, type: "onyomi"),
            ReadingSnapshot(reading: "い", primary: false, acceptedAnswer: false, type: "kunyomi"),
            ReadingSnapshot(reading: "き", primary: false, acceptedAnswer: false, type: "nanori")
        ]
        let groups = StudyReadingGroup.make(from: readings)
        #expect(groups.map(\.title) == ["On’yomi", "Kun’yomi", "Nanori"])
        #expect(groups.map { $0.readings.count } == [2, 1, 1])
        #expect(groups.flatMap(\.readings).map(\.reading) == readings)
    }

    @Test func primaryDoesNotOverrideARejectedAnswer() throws {
        let reading = ReadingSnapshot(reading: "かず", primary: true, acceptedAnswer: false, type: "nanori")
        let row = try #require(StudyReadingGroup.make(from: [reading]).first?.readings.first)
        #expect(row.statusIdentifier == "rejected")
        #expect(row.statusLabel == "Not Accepted")
        #expect(row.accessibilityLabel.contains("Not Accepted"))
    }

    @Test func radicalAndKanaVocabularyNeedNoEmptyReadingGroup() {
        #expect(StudyReadingGroup.make(from: []).isEmpty)
    }

    @Test func roleVisibilityDoesNotChangeAnswerIdentity() {
        let reading = ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)
        let standalone = StudyReadingPresentation(reading: reading, showsOrdinaryStatus: false)
        let withAlternatives = StudyReadingPresentation(reading: reading, showsOrdinaryStatus: true)
        #expect(standalone.id == withAlternatives.id)
        #expect(standalone.accessibilityLabel == withAlternatives.accessibilityLabel)
        #expect(standalone.statusLabel == nil)
        #expect(withAlternatives.statusLabel != nil)
    }

    @Test func familyQualifiersDependOnAnEnclosingSection() {
        for object in ["kanji", "vocabulary", "kana_vocabulary"] {
            let standaloneMeaning = StudyContentLabels.mnemonicTitle(for: .meaning, subjectObject: object)
            let standaloneReading = StudyContentLabels.mnemonicTitle(for: .reading, subjectObject: object)
            #expect(standaloneMeaning != standaloneReading)
            #expect(StudyContentLabels.mnemonicTitle(for: .meaning, subjectObject: object, nested: true)
                == StudyContentLabels.mnemonicTitle(for: .reading, subjectObject: object, nested: true))
        }
        #expect(StudyContentLabels.readingType(nil) == nil)
        #expect(StudyContentLabels.readingType(" ") == nil)
        #expect(StudyContentLabels.readingType("future_type") == "Future Type")
    }
}
