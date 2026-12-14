import Foundation
import WaniKaniCore

/// Each word owns one assignment. All readers see the same learning state.
struct SampleVocabulary {
    private let definition: SubjectSnapshot
    private(set) var assignment: AssignmentSnapshot

    var subject: SubjectSnapshot {
        var subject = definition
        subject.catalogState = SubjectCatalogState(assignment: assignment)
        return subject
    }

    static func examples(at now: Date) -> [Self] {
        func hoursFromNow(_ hours: TimeInterval) -> Date {
            now.addingTimeInterval(hours * 3_600)
        }

        return [
            Self(
                id: 900_001, characters: "山", meaning: "mountain", reading: "やま", romaji: "yama",
                clue: "Follow the outline of three peaks. The middle peak is the tallest.",
                example: ContextSentence(en: "It snowed on the mountain.", ja: "山に雪が降りました。"),
                stage: 1, unlockedAt: hoursFromNow(-28), startedAt: hoursFromNow(-27),
                availableAt: hoursFromNow(-23)
            ),
            Self(
                id: 900_002, characters: "川", meaning: "river", reading: "かわ", romaji: "kawa",
                clue: "Imagine the two banks of a river with a current running between them.",
                example: ContextSentence(en: "I saw a fish in the river.", ja: "川で魚を見ました。"),
                stage: 0, unlockedAt: hoursFromNow(-1)
            ),
            Self(
                id: 900_003, characters: "水", meaning: "water", reading: "みず", romaji: "mizu",
                clue: "Picture a splash of water bouncing off both sides of a stone.",
                example: ContextSentence(en: "Water, please.", ja: "水をください。"),
                stage: 4, unlockedAt: hoursFromNow(-80), startedAt: hoursFromNow(-72),
                availableAt: hoursFromNow(6)
            ),
            Self(
                id: 900_004, characters: "木", meaning: "tree", reading: "き", romaji: "ki",
                clue: "Start at the top of the trunk and follow the branches out to each side.",
                example: ContextSentence(en: "I read a book under the tree.", ja: "木の下で本を読みます。"),
                stage: 5, unlockedAt: hoursFromNow(-168), startedAt: hoursFromNow(-144),
                availableAt: hoursFromNow(72), passedAt: hoursFromNow(-26)
            )
        ]
    }

    private init(
        id: Int, characters: String, meaning: String, reading: String, romaji: String,
        clue: String, example: ContextSentence, stage: Int, unlockedAt: Date,
        startedAt: Date? = nil, availableAt: Date? = nil, passedAt: Date? = nil
    ) {
        definition = SubjectSnapshot(
            id: id, object: SubjectType.vocabulary.rawValue, characters: characters, slug: romaji, level: 1,
            meanings: [MeaningSnapshot(meaning: meaning, primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: reading, primary: true, acceptedAnswer: true)],
            meaningMnemonic: clue, readingMnemonic: "Read \(characters) on its own as \(reading) (\(romaji)).",
            contextSentences: [example], partsOfSpeech: ["noun"]
        )
        assignment = AssignmentSnapshot(
            id: id + 10_000, subjectID: id, subjectType: .vocabulary, srsStage: stage,
            availableAt: availableAt, unlockedAt: unlockedAt, startedAt: startedAt,
            passedAt: passedAt, burnedAt: nil, hidden: false
        )
    }

    mutating func advance(at date: Date, to endingStage: Int? = nil) {
        let stage = endingStage ?? (assignment.srsStage + 1)
        let delay: TimeInterval = stage == 1 ? 4 * 3_600 : 8 * 3_600
        assignment = AssignmentSnapshot(
            id: assignment.id, subjectID: assignment.subjectID, subjectType: .vocabulary, srsStage: stage,
            availableAt: stage == 9 ? nil : date.addingTimeInterval(delay),
            unlockedAt: assignment.unlockedAt, startedAt: assignment.startedAt ?? date,
            passedAt: assignment.passedAt ?? (stage == 5 ? date : nil),
            burnedAt: stage == 9 ? date : nil, hidden: false
        )
    }
}
