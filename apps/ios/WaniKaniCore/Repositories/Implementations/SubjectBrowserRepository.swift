import Foundation

@MainActor
public final class SubjectBrowserRepository: SubjectCatalogRepositoryProtocol, SearchRepositoryProtocol {
    private let persistenceManager: PersistenceManager
    private let api: WaniKaniAPI
    private let preferencesManager: PreferencesManager
    private let isCurrentAccount: @MainActor @Sendable () -> Bool
    private let readSearch: @Sendable (String, SubjectSearchFilter) async throws -> SubjectSearchCatalogRead

    public convenience init(
        persistenceManager: PersistenceManager,
        api: WaniKaniAPI,
        preferencesManager: PreferencesManager? = nil,
        isCurrentAccount: @escaping @MainActor @Sendable () -> Bool
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.subjectBrowserRepository)
        let reader = SubjectSearchStoreReader(container: persistenceManager.container)
        self.init(persistenceManager: persistenceManager, api: api,
            preferencesManager: preferencesManager ?? PreferencesManager(), isCurrentAccount: isCurrentAccount,
            readSearch: { try await reader.search(query: $0, filter: $1) })
    }

    init(persistenceManager: PersistenceManager, api: WaniKaniAPI, preferencesManager: PreferencesManager,
         isCurrentAccount: @escaping @MainActor @Sendable () -> Bool,
         readSearch: @escaping @Sendable (String, SubjectSearchFilter) async throws -> SubjectSearchCatalogRead) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.subjectBrowserRepository)
        self.persistenceManager = persistenceManager
        self.api = api
        self.preferencesManager = preferencesManager
        self.isCurrentAccount = isCurrentAccount
        self.readSearch = readSearch
    }

    public func fetchLastSuccessfulSyncDate() async -> Date? {
        preferencesManager.lastSyncDate
    }

    public func fetchSubjects(level: Int?) async throws -> [SubjectSnapshot] {
        var subjects = persistenceManager.fetchSubjectSnapshots(level: level)
        if subjects.isEmpty {
            let fetched = try await api.getAllSubjects(levels: level.map { [$0] })
            persistenceManager.saveSubjects(fetched)
            subjects = persistenceManager.fetchSubjectSnapshots(level: level)
        }
        return subjectsWithCatalogState(subjects).sorted(by: subjectSort)
    }

    public func searchSubjects(query: String) async throws -> [SubjectSnapshot] {
        try await searchSubjectResults(query: query).subjects
    }

    public func searchSubjectResults(query: String) async throws -> SubjectSearchResults {
        try await searchSubjectResults(query: query, filter: .all)
    }

    public func searchSubjectResults(query: String, filter: SubjectSearchFilter) async throws -> SubjectSearchResults {
        try requireCurrentSearchOwner()
        try filter.validate()
        let normalizedQuery = normalized(query)
        guard !normalizedQuery.isEmpty else {
            return SubjectSearchResults(subjects: [], totalCount: 0)
        }

        var read = try await readSearch(query, filter)
        try requireCurrentSearchOwner()
        if read.catalogIsEmpty {
            let fetched = try await api.getAllSubjects()
            try requireCurrentSearchOwner()
            try persistenceManager.saveSubjectsOrThrow(fetched)
            read = try await readSearch(query, filter)
            try requireCurrentSearchOwner()
        }
        return read.results
    }

    private func requireCurrentSearchOwner() throws {
        try Task.checkCancellation()
        guard isCurrentAccount() else { throw SubjectRepositoryError.accountChanged }
    }

    private func subjectsWithCatalogState(_ subjects: [SubjectSnapshot]) -> [SubjectSnapshot] {
        let assignmentsBySubjectID = Dictionary(
            uniqueKeysWithValues: persistenceManager.fetchAssignmentSnapshots()
                .filter { !$0.hidden }
                .map { ($0.subjectID, $0) }
        )
        return subjects.map { subject in
            var enriched = subject
            enriched.catalogState = SubjectCatalogState(
                assignment: assignmentsBySubjectID[subject.id]
            )
            return enriched
        }
    }

    private func normalized(_ value: String) -> String {
        value
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func subjectSort(_ lhs: SubjectSnapshot, _ rhs: SubjectSnapshot) -> Bool {
        if lhs.level != rhs.level { return lhs.level < rhs.level }
        return subjectTypeAndPositionSort(lhs, rhs)
    }

    private func subjectTypeAndPositionSort(_ lhs: SubjectSnapshot, _ rhs: SubjectSnapshot) -> Bool {
        let lhsType = subjectTypeOrder(lhs.object)
        let rhsType = subjectTypeOrder(rhs.object)
        if lhsType != rhsType { return lhsType < rhsType }
        switch (lhs.lessonPosition, rhs.lessonPosition) {
        case let (lhsPosition?, rhsPosition?) where lhsPosition != rhsPosition:
            return lhsPosition < rhsPosition
        case (_?, nil): return true
        case (nil, _?): return false
        default: break
        }
        let slugOrder = lhs.slug.localizedCaseInsensitiveCompare(rhs.slug)
        if slugOrder != .orderedSame { return slugOrder == .orderedAscending }
        return lhs.id < rhs.id
    }

    private func subjectTypeOrder(_ object: String) -> Int {
        let typeOrder = ["radical": 0, "kanji": 1, "vocabulary": 2, "kana_vocabulary": 3]
        return typeOrder[object] ?? 4
    }
}
