import Foundation
import SwiftData

struct SubjectSearchCatalogRead: Sendable {
    let catalogIsEmpty: Bool
    let results: SubjectSearchResults
}

/// A fresh background read context preserves storage errors and committed values.
actor SubjectSearchStoreReader {
    private let container: ModelContainer

    init(container: ModelContainer) { self.container = container }

    func search(query: String, filter: SubjectSearchFilter) throws -> SubjectSearchCatalogRead {
        try Task.checkCancellation()
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let stored = try context.fetch(FetchDescriptor<PersistentSubject>())
        let assignments = try context.fetch(FetchDescriptor<PersistentAssignment>())
        var bySubject: [Int: AssignmentSnapshot] = [:]
        for value in assignments where !value.hidden {
            try Task.checkCancellation()
            guard bySubject[value.subjectID] == nil else { throw SubjectSearchReadError.duplicateAssignmentSubjectID }
            bySubject[value.subjectID] = AssignmentSnapshot(from: value)
        }
        let subjects = try stored.map { value in
            try Task.checkCancellation()
            var subject = SubjectSnapshot(from: value)
            subject.catalogState = SubjectCatalogState(assignment: bySubject[value.id])
            return subject
        }
        let results = try SubjectSearchMatcher.results(in: subjects, query: query, locale: .current, filter: filter)
        return SubjectSearchCatalogRead(catalogIsEmpty: stored.isEmpty, results: results)
    }
}
