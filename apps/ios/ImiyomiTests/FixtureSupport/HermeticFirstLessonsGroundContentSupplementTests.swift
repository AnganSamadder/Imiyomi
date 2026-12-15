import Foundation
import Testing
import WaniKaniCore

struct HermeticFirstLessonsGroundContentSupplementTests {
    @Test
    func test_make_canonicalGround_preservesIdentityPolicyAndInput() throws {
        let seed = try HermeticFirstLessonsInitialAccountSeed.make(
            studyDate: Date(timeIntervalSince1970: 1_736_956_800)
        )
        let original = try #require(seed.subjects.first { $0.id == 930_008 })
        let display = try HermeticFirstLessonsGroundContentSupplement.make(for: original)

        #expect(display.subject.id == original.id)
        #expect(display.subject.object == original.object)
        #expect(display.subject.slug == original.slug)
        #expect(display.subject.level == original.level)
        #expect(display.subject.catalogState == original.catalogState)
        #expect(display.subject.meanings == original.meanings)
        #expect(display.subject.acceptedMeanings == ["Ground"])
        #expect(display.subject.characters == "一")
        #expect(display.subject.amalgamationSubjectIDs == [950_001, 950_002, 950_003])
        #expect(display.subject == ground(characters: "一", exampleIDs: [950_001, 950_002, 950_003]))
        #expect(display.subject.meaningMnemonic == nil)
        #expect(display.subject.meaningHint == nil)
        #expect(display.subject.readingMnemonic == nil)
        #expect(display.subject.readingHint == nil)
        #expect(display.subject.readings.isEmpty)
        #expect(display.subject.characterImages.isEmpty)
        #expect(display.subject.documentURL == nil)
        #expect(display.subject.pronunciationAudios.isEmpty)
        #expect(original.characters == nil)
        #expect(original.amalgamationSubjectIDs.isEmpty)
        #expect(seed.subjects.first { $0.id == original.id } == original)
    }

    @Test
    func test_make_examples_resolveOrderedDisplayOnlyIdentities() throws {
        let display = try HermeticFirstLessonsGroundContentSupplement.make(for: ground())
        #expect(display.relatedSubjects.map(\.id) == display.subject.amalgamationSubjectIDs)
        #expect(display.relatedSubjects.map(\.characters) == ["一", "三", "上"].map(Optional.some))
        #expect(display.relatedSubjects.map(\.primaryMeaning) == ["One", "Three", "Above"].map(Optional.some))
        #expect(Set(display.relatedSubjects.map(\.id)).count == 3)
        #expect(display.relatedSubjects.allSatisfy {
            $0.object == "kanji" && $0.catalogState == .locked && $0.level == 1
                && $0.acceptedMeanings.isEmpty && $0.acceptedReadings.isEmpty
                && $0.documentURL == nil && $0.lessonPosition == nil
                && $0.characterImages.isEmpty && $0.pronunciationAudios.isEmpty
                && $0.meaningMnemonic == nil && $0.readingMnemonic == nil
                && $0.componentSubjectIDs.isEmpty && $0.amalgamationSubjectIDs.isEmpty
        })
        #expect(display.syntheticMetadataNotice.contains("Synthetic"))
        #expect(display.syntheticMetadataNotice.contains("not official API"))
    }

    @Test
    func test_make_repeatedAndPreviouslySupplementedInput_isDeterministicAndIdempotent() throws {
        let first = try HermeticFirstLessonsGroundContentSupplement.make(for: ground())
        #expect(try HermeticFirstLessonsGroundContentSupplement.make(for: ground()) == first)
        #expect(try HermeticFirstLessonsGroundContentSupplement.make(for: first.subject) == first)
    }

    @Test
    func test_make_preservesRevisionOneAccountAndQueueIdentity() throws {
        let date = Date(timeIntervalSince1970: 1_736_956_800)
        let seed = try HermeticFirstLessonsInitialAccountSeed.make(studyDate: date)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let before = try encoder.encode(seed)
        let ground = try #require(seed.subjects.first { $0.id == 930_008 })
        let display = try HermeticFirstLessonsGroundContentSupplement.make(for: ground)

        #expect(HermeticFirstLessonsInitialAccountSeed.revision == 1)
        #expect(seed.subjects.count == 25)
        #expect(seed.assignments.count == 25)
        #expect(seed.assignments.map(\.id) == Array(940_001...940_025))
        #expect(seed.assignments.map(\.subjectID) == Array(930_001...930_025))
        #expect(seed.assignments.allSatisfy { $0.isAvailableForLesson })
        #expect(Set(display.relatedSubjects.map(\.id)).isDisjoint(with: seed.subjects.map(\.id)))
        #expect(Set(display.relatedSubjects.map(\.id)).isDisjoint(with: seed.assignments.map(\.subjectID)))
        #expect(seed.subjects.allSatisfy {
            $0.characters == nil && $0.meaningMnemonic == nil && $0.amalgamationSubjectIDs.isEmpty
        })
        let repeated = try HermeticFirstLessonsInitialAccountSeed.make(studyDate: date)
        #expect(seed == repeated)
        #expect(try encoder.encode(seed) == before)
        #expect(try JSONDecoder().decode(HermeticFixtureAccountProjection.self, from: before) == seed)
    }

    enum InvalidInput: CaseIterable {
        case id, object, slug, level, name, answerPolicy, glyph, partialRelations, mnemonic
    }

    @Test(arguments: InvalidInput.allCases)
    func test_make_incompatibleIdentityOrContent_refusesWithoutApplying(input: InvalidInput) {
        let original = ground(
            id: input == .id ? 930_009 : 930_008,
            object: input == .object ? "kanji" : "radical",
            characters: input == .glyph ? "土" : nil,
            slug: input == .slug ? "other" : "ground",
            level: input == .level ? 2 : 1,
            name: input == .name ? "Other" : "Ground",
            acceptedAnswer: input != .answerPolicy,
            mnemonic: input == .mnemonic ? "Preserve existing material." : nil,
            exampleIDs: input == .partialRelations ? [950_001] : []
        )
        #expect(throws: HermeticFirstLessonsGroundContentSupplement.InputError.incompatibleGround) {
            try HermeticFirstLessonsGroundContentSupplement.make(for: original)
        }
    }

    private func ground(
        id: Int = 930_008, object: String = "radical", characters: String? = nil,
        slug: String = "ground", level: Int = 1, name: String = "Ground",
        acceptedAnswer: Bool = true, mnemonic: String? = nil, exampleIDs: [Int] = []
    ) -> SubjectSnapshot {
        SubjectSnapshot(
            id: id, object: object, characters: characters, slug: slug, level: level,
            meanings: [MeaningSnapshot(meaning: name, primary: true, acceptedAnswer: acceptedAnswer)],
            readings: [], meaningMnemonic: mnemonic, amalgamationSubjectIDs: exampleIDs,
            catalogState: .inLessons
        )
    }
}
