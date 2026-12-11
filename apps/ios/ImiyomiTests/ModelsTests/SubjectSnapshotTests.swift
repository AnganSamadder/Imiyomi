import Foundation
import Testing
import WaniKaniCore

struct SubjectSnapshotTests {
    @Test func roundTripPreservesCompleteSubjectAndCodableKeys() throws {
        let subject = makeSubject()
        let data = try JSONEncoder().encode(subject)
        let decoded = try JSONDecoder().decode(SubjectSnapshot.self, from: data)
        #expect(decoded == subject)
        #expect(Set([subject, decoded]).count == 1)
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(json.keys) == Set([
            "id", "object", "characters", "characterImages", "slug", "level", "lessonPosition",
            "documentURL", "meanings", "readings", "meaningMnemonic", "meaningHint",
            "readingMnemonic", "readingHint", "auxiliaryMeanings", "contextSentences",
            "pronunciationAudios", "componentSubjectIDs", "amalgamationSubjectIDs",
            "visuallySimilarSubjectIDs", "partsOfSpeech", "catalogState"
        ]))
        let meanings = try #require(json["meanings"] as? [[String: Any]])
        #expect(meanings.first?["acceptedAnswer"] as? Bool == false)
        #expect(meanings.first?["accepted_answer"] == nil)
        let readings = try #require(json["readings"] as? [[String: Any]])
        #expect(readings.first?["acceptedAnswer"] as? Bool == false)
        #expect(readings.first?["accepted_answer"] == nil)
    }

    @Test func absentOptionalCatalogStateDecodesWithoutChangingOtherFields() throws {
        var subject = makeSubject()
        var json = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(subject)) as? [String: Any]
        )
        json.removeValue(forKey: "catalogState")
        let decoded = try JSONDecoder().decode(
            SubjectSnapshot.self, from: JSONSerialization.data(withJSONObject: json)
        )
        subject.catalogState = nil
        #expect(decoded == subject)
    }

    @Test func acceptedAnswersUseAcceptanceFlagsWhilePrimaryAnswersUsePrimaryFlags() {
        let subject = makeSubject()
        #expect(subject.acceptedMeanings == ["Room", "Chamber"])
        #expect(subject.acceptedReadings == ["へや", "ヘヤ"])
        #expect(subject.primaryMeaning == "Space")
        #expect(subject.primaryReading == "ま")
        #expect(subject.hasReadings)
        #expect(subject.auxiliaryMeanings == [AuxiliaryMeaning(meaning: "Den", type: "whitelist")])
    }

    @Test func minimalSnapshotKeepsEmptyCollectionsAndOptionalDefaults() {
        let subject = SubjectSnapshot(
            id: 1, object: "radical", characters: nil, slug: "fixture", level: 1,
            meanings: [], readings: []
        )
        #expect(subject.primaryMeaning == nil)
        #expect(subject.primaryReading == nil)
        #expect(subject.acceptedMeanings.isEmpty)
        #expect(subject.acceptedReadings.isEmpty)
        #expect(subject.hasReadings == false)
        #expect(subject.preferredCharacterImageURL == nil)
        #expect(subject.catalogState == nil)
    }

    @Test func artworkSelectionUsesFirstPNGAndPreservesMetadata() {
        let subject = makeSubject()
        #expect(subject.preferredCharacterImageURL?.absoluteString == "https://example.invalid/first.png")
        #expect(subject.characterImages[1].metadata?.inlineStyles == true)
    }

    @Test func artworkSelectionSupportsSVGOnlyAndExtensionlessURLs() {
        let subject = SubjectSnapshot(
            id: 1, object: "radical", characters: nil,
            characterImages: [CharacterImage(
                url: "https://files.wanikani.com/extensionless-glyph", contentType: "image/svg+xml"
            )], slug: "pope", level: 10, meanings: [], readings: []
        )
        #expect(subject.preferredCharacterImageURL?.absoluteString ==
                "https://files.wanikani.com/extensionless-glyph")
    }

    @Test func artworkSelectionSkipsInvalidAndUnsupportedEntries() {
        let subject = SubjectSnapshot(
            id: 1, object: "radical", characters: "",
            characterImages: [
                CharacterImage(url: "relative.png", contentType: "image/png"),
                CharacterImage(url: "javascript:alert(1)", contentType: "image/png"),
                CharacterImage(url: "https://example.invalid/art.gif", contentType: "image/gif"),
                CharacterImage(url: "https://example.invalid/art", contentType: "IMAGE/SVG+XML")
            ], slug: "pope", level: 10, meanings: [], readings: []
        )
        #expect(subject.preferredCharacterImageURL?.absoluteString == "https://example.invalid/art")
    }

    // Preserves the isolated assertions in SubjectBrowserRepositoryTests.swift156–174.
    @Test func subjectCatalogStateClassifiesAssignmentLifecycle() {
        let inLessons = makeAssignment(srsStage: 0, startedAt: nil)
        let inReviews = makeAssignment(srsStage: 4, startedAt: Date(timeIntervalSince1970: 200))
        let burned = makeAssignment(
            srsStage: 9, startedAt: Date(timeIntervalSince1970: 200),
            burnedAt: Date(timeIntervalSince1970: 300)
        )
        #expect(SubjectCatalogState(assignment: nil) == .locked)
        #expect(SubjectCatalogState(assignment: inLessons) == .inLessons)
        #expect(SubjectCatalogState(assignment: inReviews) == .inReviews)
        #expect(SubjectCatalogState(assignment: burned) == .burned)
    }

    @Test func hiddenAssignmentWinsAndEitherBurnSignalClassifiesBurned() {
        #expect(SubjectCatalogState(assignment: makeAssignment(srsStage: 9, hidden: true)) == .locked)
        #expect(SubjectCatalogState(assignment: makeAssignment(srsStage: 9)) == .burned)
        #expect(SubjectCatalogState(assignment: makeAssignment(
            srsStage: 4, burnedAt: Date(timeIntervalSince1970: 300)
        )) == .burned)
    }

    @Test func assignmentRoundTripPreservesDatesTypeAndEligibility() throws {
        let assignment = makeAssignment(srsStage: 0, startedAt: nil, availableAt: .distantPast)
        let decoded = try JSONDecoder().decode(
            AssignmentSnapshot.self, from: JSONEncoder().encode(assignment)
        )
        #expect(decoded == assignment)
        #expect(decoded.isAvailableForLesson)
        #expect(decoded.isAvailableForReview)
        #expect(makeAssignment(srsStage: 0, startedAt: nil, unlockedAt: nil).isAvailableForLesson == false)
        #expect(makeAssignment(srsStage: 1, startedAt: nil).isAvailableForLesson == false)
        #expect(makeAssignment(srsStage: 0).isAvailableForLesson == false)
        #expect(makeAssignment(availableAt: nil).isAvailableForReview == false)
        #expect(makeAssignment(availableAt: .distantFuture).isAvailableForReview == false)
    }

    @Test(arguments: [(-1, "Unknown"), (0, "Initiate"), (1, "Apprentice"), (4, "Apprentice"),
                      (5, "Guru"), (6, "Guru"), (7, "Master"), (8, "Enlightened"),
                      (9, "Burned"), (10, "Unknown")])
    func stageNamesRemainCompatible(stage: Int, name: String) {
        #expect(makeAssignment(srsStage: stage).srsStageName == name)
    }

    @Test(arguments: [(SubjectCatalogState.locked, "Locked", "lock.fill"),
                      (.inLessons, "In Lessons", "book.fill"),
                      (.inReviews, "In Reviews", "arrow.trianglehead.2.clockwise.rotate.90"),
                      (.burned, "Burned", "flame.fill")])
    func catalogLabelsRemainCompatible(state: SubjectCatalogState, name: String, image: String) {
        #expect(state.displayName == name)
        #expect(state.systemImage == image)
    }

    private func makeAssignment(
        srsStage: Int = 4, startedAt: Date? = Date(timeIntervalSince1970: 200),
        burnedAt: Date? = nil, hidden: Bool = false, availableAt: Date? = nil,
        unlockedAt: Date? = Date(timeIntervalSince1970: 100)
    ) -> AssignmentSnapshot {
        AssignmentSnapshot(
            id: 11, subjectID: 1, subjectType: .vocabulary, srsStage: srsStage,
            availableAt: availableAt, unlockedAt: unlockedAt, startedAt: startedAt,
            passedAt: Date(timeIntervalSince1970: 250), burnedAt: burnedAt, hidden: hidden
        )
    }

    private func makeSubject() -> SubjectSnapshot {
        SubjectSnapshot(
            id: 1, object: "vocabulary", characters: "部屋",
            characterImages: [
                CharacterImage(url: "https://example.invalid/art.svg", contentType: "image/svg+xml"),
                CharacterImage(url: "https://example.invalid/first.png", contentType: "IMAGE/PNG",
                               metadata: ImageMetadata(inlineStyles: true)),
                CharacterImage(url: "https://example.invalid/second.png", contentType: "image/png")
            ], slug: "room", level: 9, lessonPosition: 3, documentURL: "https://example.invalid/room",
            meanings: [
                MeaningSnapshot(meaning: "Space", primary: true, acceptedAnswer: false),
                MeaningSnapshot(meaning: "Room", primary: false, acceptedAnswer: true),
                MeaningSnapshot(meaning: "Chamber", primary: false, acceptedAnswer: true)
            ], readings: [
                ReadingSnapshot(reading: "ま", primary: true, acceptedAnswer: false, type: "kunyomi"),
                ReadingSnapshot(reading: "へや", primary: false, acceptedAnswer: true),
                ReadingSnapshot(reading: "ヘヤ", primary: false, acceptedAnswer: true)
            ], meaningMnemonic: "Meaning mnemonic", meaningHint: "Meaning hint",
            readingMnemonic: "Reading mnemonic", readingHint: "Reading hint",
            auxiliaryMeanings: [AuxiliaryMeaning(meaning: "Den", type: "whitelist")],
            contextSentences: [ContextSentence(en: "A room.", ja: "部屋。")],
            pronunciationAudios: [PronunciationAudio(
                url: "https://example.invalid/audio.mp3", contentType: "audio/mpeg",
                metadata: AudioMetadata(gender: "fixture", sourceID: 2, pronunciation: "へや",
                                        voiceActorID: 3, voiceActorName: "Fixture", voiceDescription: "Test")
            )], componentSubjectIDs: [2], amalgamationSubjectIDs: [3], visuallySimilarSubjectIDs: [4],
            partsOfSpeech: ["noun"], catalogState: .inReviews
        )
    }
}
