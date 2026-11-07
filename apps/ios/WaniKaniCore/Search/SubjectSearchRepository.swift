import Foundation

public actor SubjectSearchRepository: SearchRepositoryProtocol {
    private let api: WaniKaniAPI
    private var corpus: [SubjectSnapshot]?

    public init(api: WaniKaniAPI) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.subjectBrowserRepository)
        self.api = api
    }

    public func searchSubjects(query: String) async throws -> [SubjectSnapshot] {
        try await searchSubjectResults(query: query).subjects
    }

    public func searchSubjectResults(query: String) async throws -> SubjectSearchResults {
        try Task.checkCancellation()
        guard query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false else {
            return SubjectSearchResults(subjects: [], totalCount: 0)
        }
        let locale = Locale.current
        if corpus == nil {
            let subjects = try await api.getAllSubjects()
            var snapshots: [SubjectSnapshot] = []
            var identifiers = Set<Int>()
            snapshots.reserveCapacity(subjects.count)
            for subject in subjects {
                try Task.checkCancellation()
                guard identifiers.insert(subject.id).inserted else { throw SubjectSearchReadError.duplicateSubjectID }
                snapshots.append(SubjectSnapshot(subject: subject))
            }
            try Task.checkCancellation()
            corpus = snapshots
        }
        return try SubjectSearchMatcher.results(in: corpus ?? [], query: query, locale: locale)
    }
}

public enum SubjectSearchReadError: Error, Equatable {
    case duplicateSubjectID, duplicateAssignmentSubjectID
}
