import Foundation
import SwiftData

/// A fresh read context keeps catalog traversal off the main actor and out of the typing path.
actor ExtraStudyMixUpReader {
    private let container: ModelContainer

    init(container: ModelContainer) {
        self.container = container
    }

    func find(_ query: ExtraStudyMixUp, access: SubjectAccess) throws -> ExtraStudyMixUp.Result {
        try Task.checkCancellation()
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let users = try context.fetch(FetchDescriptor<PersistentUser>())
        guard users.count == 1, users.first?.id == access.accountID else {
            throw ExtraStudyReadError.persistenceUnavailable
        }
        let learned = Set(try context.fetch(FetchDescriptor<PersistentAssignment>()).compactMap { assignment in
            !assignment.hidden && assignment.startedAt != nil && (1...9).contains(assignment.srsStage)
                ? assignment.subjectID : nil
        })
        guard learned.contains(query.prompt.id) else { return .noMatch }
        try Task.checkCancellation()
        var materials = FetchDescriptor<PersistentStudyMaterial>()
        materials.propertiesToFetch = [\.subjectID, \.meaningSynonyms]
        var synonyms: [Int: [String]] = [:]
        for material in try context.fetch(materials) where learned.contains(material.subjectID) {
            synonyms[material.subjectID] = material.meaningSynonyms
        }

        try Task.checkCancellation()
        var descriptor = access.visibleSubjects
        descriptor.relationshipKeyPathsForPrefetching = [\.meanings]
        let rows = try context.fetch(descriptor)
        guard rows.contains(where: { $0.id == query.prompt.id && $0.hiddenAt == nil }) else { return .noMatch }
        let decoder = JSONDecoder()
        let subjects = rows.lazy.filter { learned.contains($0.id) && $0.hiddenAt == nil }.map { row in
            // Skip audio, examples, artwork and mnemonics, even for matched items.
            SubjectSnapshot(
                id: row.id, object: row.object, characters: row.characters, slug: row.slug, level: row.level,
                meanings: row.meanings.map { MeaningSnapshot(from: $0) },
                readings: row.readings.map { ReadingSnapshot(from: $0) },
                auxiliaryMeanings: row.auxiliaryMeaningsJSON.flatMap {
                    try? decoder.decode([AuxiliaryMeaning].self, from: $0)
                } ?? [],
                componentSubjectIDs: row.id == query.prompt.id ? row.componentSubjectIDsJSON.flatMap {
                    try? decoder.decode([Int].self, from: $0)
                } ?? [] : [],
                partsOfSpeech: query.kind == .meaning ? row.partsOfSpeechJSON.flatMap {
                    try? decoder.decode([String].self, from: $0)
                } ?? [] : []
            )
        }
        return try query.find(in: subjects, synonyms: synonyms)
    }
}
