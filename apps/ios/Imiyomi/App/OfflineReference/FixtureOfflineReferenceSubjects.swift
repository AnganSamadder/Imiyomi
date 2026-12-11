import Foundation
import WaniKaniCore

/// Converts only existing synthetic snapshots. No live store or API constructor.
enum FixtureOfflineReferenceSubjects {
    static func values(_ snapshots: [SubjectSnapshot], now: Date) -> [SubjectData] {
        let provided =
            snapshots.isEmpty
            ? [
                SubjectSnapshot(
                    id: 101, object: "radical", characters: "一", slug: "ground",
                    level: 1, meanings: [MeaningSnapshot(meaning: "Ground", primary: true, acceptedAnswer: true)],
                    readings: [],
                    meaningMnemonic: "Synthetic reference mnemonic.")
            ] : snapshots
        // Related lesson cards can contain identity/meaning summaries without
        // readings. Keep those cards in their original journeys; they are not
        // complete definition downloads. Core still validates every source row.
        let definitions = provided.filter { snapshot in
            !["kanji", "vocabulary"].contains(snapshot.object) || !snapshot.readings.isEmpty
        }
        return
            (definitions + [
                SubjectSnapshot(
                    id: 9_900_001, object: "radical", characters: nil,
                    slug: "synthetic-image-radical", level: 1,
                    meanings: [MeaningSnapshot(meaning: "Image Fixture", primary: true, acceptedAnswer: true)],
                    readings: [],
                    meaningMnemonic: "Synthetic image-only radical with a saved name.")
            ]).map { value($0, now: now) }
    }

    private static func value(_ snapshot: SubjectSnapshot, now: Date) -> SubjectData {
        let meanings = snapshot.meanings.map {
            Meaning(meaning: $0.meaning, primary: $0.primary, acceptedAnswer: $0.acceptedAnswer)
        }
        let readings = snapshot.readings.map {
            Reading(reading: $0.reading, primary: $0.primary, acceptedAnswer: $0.acceptedAnswer, type: $0.type)
        }
        let auxiliary = snapshot.auxiliaryMeanings.map { AuxiliaryMeaning(meaning: $0.meaning, type: $0.type) }
        let content: SubjectContent
        switch snapshot.object {
        case "radical":
            content = .radical(
                RadicalData(
                    createdAt: now, level: snapshot.level, slug: snapshot.slug,
                    documentURL: "", characters: snapshot.characters, characterImages: [], meanings: meanings,
                    auxiliaryMeanings: auxiliary, amalgamationSubjectIDs: snapshot.amalgamationSubjectIDs,
                    meaningMnemonic: snapshot.meaningMnemonic ?? "", lessonPosition: snapshot.lessonPosition ?? 1,
                    spacedRepetitionSystemID: 1))
        case "kanji":
            content = .kanji(
                KanjiData(
                    createdAt: now, level: snapshot.level, slug: snapshot.slug,
                    documentURL: "", characters: snapshot.characters ?? "", meanings: meanings,
                    auxiliaryMeanings: auxiliary,
                    readings: readings, componentSubjectIDs: snapshot.componentSubjectIDs,
                    amalgamationSubjectIDs: snapshot.amalgamationSubjectIDs,
                    visuallySimilarSubjectIDs: snapshot.visuallySimilarSubjectIDs,
                    meaningMnemonic: snapshot.meaningMnemonic ?? "", meaningHint: snapshot.meaningHint,
                    readingMnemonic: snapshot.readingMnemonic ?? "", readingHint: snapshot.readingHint,
                    lessonPosition: snapshot.lessonPosition ?? 1, spacedRepetitionSystemID: 1))
        default:
            content = .vocabulary(
                VocabularyData(
                    createdAt: now, level: snapshot.level, slug: snapshot.slug,
                    documentURL: "", characters: snapshot.characters ?? "", meanings: meanings,
                    auxiliaryMeanings: auxiliary,
                    readings: readings, partsOfSpeech: snapshot.partsOfSpeech,
                    componentSubjectIDs: snapshot.componentSubjectIDs,
                    meaningMnemonic: snapshot.meaningMnemonic ?? "", readingMnemonic: snapshot.readingMnemonic ?? "",
                    contextSentences: snapshot.contextSentences, pronunciationAudios: [],
                    lessonPosition: snapshot.lessonPosition ?? 1, spacedRepetitionSystemID: 1))
        }
        return SubjectData(id: snapshot.id, object: snapshot.object, url: "", dataUpdatedAt: now, data: content)
    }
}
