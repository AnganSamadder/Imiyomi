import Foundation

public extension SubjectSnapshot {
    init(subject: SubjectData) {
        func meanings(_ values: [Meaning]) -> [MeaningSnapshot] {
            values.map { MeaningSnapshot(meaning: $0.meaning, primary: $0.primary, acceptedAnswer: $0.acceptedAnswer) }
        }
        func readings(_ values: [Reading]) -> [ReadingSnapshot] {
            values.map { ReadingSnapshot(reading: $0.reading, primary: $0.primary,
                                        acceptedAnswer: $0.acceptedAnswer, type: $0.type) }
        }
        switch subject.data {
        case .radical(let data):
            self.init(id: subject.id, object: subject.object, characters: data.characters,
                      characterImages: data.characterImages, slug: data.slug, level: data.level,
                      lessonPosition: data.lessonPosition, documentURL: data.documentURL,
                      meanings: meanings(data.meanings), readings: [], meaningMnemonic: data.meaningMnemonic,
                      auxiliaryMeanings: data.auxiliaryMeanings, amalgamationSubjectIDs: data.amalgamationSubjectIDs)
        case .kanji(let data):
            self.init(id: subject.id, object: subject.object, characters: data.characters,
                      slug: data.slug, level: data.level, lessonPosition: data.lessonPosition,
                      documentURL: data.documentURL, meanings: meanings(data.meanings), readings: readings(data.readings),
                      meaningMnemonic: data.meaningMnemonic, meaningHint: data.meaningHint,
                      readingMnemonic: data.readingMnemonic, readingHint: data.readingHint,
                      auxiliaryMeanings: data.auxiliaryMeanings, componentSubjectIDs: data.componentSubjectIDs,
                      amalgamationSubjectIDs: data.amalgamationSubjectIDs,
                      visuallySimilarSubjectIDs: data.visuallySimilarSubjectIDs)
        case .vocabulary(let data):
            self.init(id: subject.id, object: subject.object, characters: data.characters,
                      slug: data.slug, level: data.level, lessonPosition: data.lessonPosition,
                      documentURL: data.documentURL, meanings: meanings(data.meanings), readings: readings(data.readings),
                      meaningMnemonic: data.meaningMnemonic, readingMnemonic: data.readingMnemonic,
                      auxiliaryMeanings: data.auxiliaryMeanings, contextSentences: data.contextSentences,
                      pronunciationAudios: data.pronunciationAudios, componentSubjectIDs: data.componentSubjectIDs,
                      partsOfSpeech: data.partsOfSpeech)
        }
    }
}
