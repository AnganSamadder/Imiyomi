/// A pure Lesson-display overlay; never an admitted fixture account seed.
///
/// Observed glyphs/names come only from the saved public Ground illustration.
/// Local identities, levels, slugs and relationship order are synthetic metadata.
/// The revision-1 initial seed, grading policy and stored account remain unchanged.
public enum HermeticFirstLessonsGroundContentSupplement {
    /// Refuses incompatible input rather than replacing existing or unknown content.
    public enum InputError: Error, Equatable, Sendable {
        case incompatibleGround
    }

    /// Nonpersistent display values, with no assignment or queue construction API.
    public struct Display: Equatable, Sendable {
        /// A copy of the canonical fixture Ground subject with its observed glyph/examples.
        public let subject: SubjectSnapshot
        /// Display-only examples, in the exact order referenced by `subject`.
        public let relatedSubjects: [SubjectSnapshot]
        /// Required distinction between observed labels and synthetic model metadata.
        public let syntheticMetadataNotice: String
    }

    private static let exampleIDs = [950_001, 950_002, 950_003]

    /// Supplements only the canonical in-Lessons Ground snapshot or this exact overlay.
    ///
    /// Rejects arbitrary slug matches, changed answer policy and preexisting material.
    /// The input is immutable; repeated application produces the same value. Root must
    /// call this only inside the admitted, default-deny first-Lessons fixture branch.
    public static func make(for subject: SubjectSnapshot) throws -> Display {
        let isBaseline = subject.characters == nil && subject.amalgamationSubjectIDs.isEmpty
        let isPreviousOverlay = subject.characters == "一" && subject.amalgamationSubjectIDs == exampleIDs
        guard subject.id == 930_008,
              subject.object == "radical", subject.slug == "ground", subject.level == 1,
              subject.catalogState == .inLessons,
              subject.meanings == [MeaningSnapshot(meaning: "Ground", primary: true, acceptedAnswer: true)],
              isBaseline || isPreviousOverlay,
              subject.characterImages.isEmpty, subject.lessonPosition == nil,
              subject.documentURL == nil, subject.readings.isEmpty,
              subject.meaningMnemonic == nil, subject.meaningHint == nil,
              subject.readingMnemonic == nil, subject.readingHint == nil,
              subject.auxiliaryMeanings.isEmpty, subject.contextSentences.isEmpty,
              subject.pronunciationAudios.isEmpty, subject.componentSubjectIDs.isEmpty,
              subject.visuallySimilarSubjectIDs.isEmpty, subject.partsOfSpeech.isEmpty else {
            throw InputError.incompatibleGround
        }

        let displaySubject = SubjectSnapshot(
            id: subject.id, object: subject.object, characters: "一",
            characterImages: subject.characterImages, slug: subject.slug, level: subject.level,
            lessonPosition: subject.lessonPosition, documentURL: subject.documentURL,
            meanings: subject.meanings, readings: subject.readings,
            meaningMnemonic: subject.meaningMnemonic, meaningHint: subject.meaningHint,
            readingMnemonic: subject.readingMnemonic, readingHint: subject.readingHint,
            auxiliaryMeanings: subject.auxiliaryMeanings, contextSentences: subject.contextSentences,
            pronunciationAudios: subject.pronunciationAudios,
            componentSubjectIDs: subject.componentSubjectIDs, amalgamationSubjectIDs: exampleIDs,
            visuallySimilarSubjectIDs: subject.visuallySimilarSubjectIDs,
            partsOfSpeech: subject.partsOfSpeech, catalogState: subject.catalogState
        )
        let examples = [
            example(id: 950_001, glyph: "一", name: "One", slug: "fixture-ground-example-one"),
            example(id: 950_002, glyph: "三", name: "Three", slug: "fixture-ground-example-three"),
            example(id: 950_003, glyph: "上", name: "Above", slug: "fixture-ground-example-above")
        ]
        return Display(
            subject: displaySubject,
            relatedSubjects: examples,
            syntheticMetadataNotice:
                "Synthetic fixture example IDs, slugs, display level 1 and relationship order; not official API records. Display labels are not grading answers."
        )
    }

    private static func example(id: Int, glyph: String, name: String, slug: String) -> SubjectSnapshot {
        SubjectSnapshot(
            id: id, object: "kanji", characters: glyph, slug: slug,
            // SubjectSnapshot requires a level: 1 is a local display placeholder only.
            level: 1,
            // The image supplies a display name, not an accepted-answer policy.
            meanings: [MeaningSnapshot(meaning: name, primary: true, acceptedAnswer: false)],
            readings: [], catalogState: .locked
        )
    }
}
