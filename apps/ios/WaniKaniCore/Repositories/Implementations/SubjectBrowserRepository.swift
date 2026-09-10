import Foundation

@MainActor
public final class SubjectBrowserRepository: SubjectCatalogRepositoryProtocol, SearchRepositoryProtocol {
    private static let maximumVisibleSearchResults = 500

    private let persistenceManager: PersistenceManager
    private let api: WaniKaniAPI
    private let preferencesManager: PreferencesManager

    public init(
        persistenceManager: PersistenceManager,
        api: WaniKaniAPI,
        preferencesManager: PreferencesManager? = nil
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.subjectBrowserRepository)
        self.persistenceManager = persistenceManager
        self.api = api
        self.preferencesManager = preferencesManager ?? PreferencesManager()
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
        let normalizedQuery = normalized(query)
        guard !normalizedQuery.isEmpty else {
            return SubjectSearchResults(subjects: [], totalCount: 0)
        }

        var subjects = persistenceManager.fetchSubjectSnapshots()
        if subjects.isEmpty {
            let fetched = try await api.getAllSubjects()
            persistenceManager.saveSubjects(fetched)
            subjects = persistenceManager.fetchSubjectSnapshots()
        }

        let matchingSubjects = subjectsWithCatalogState(subjects)
            .filter { subject in
                searchableValues(for: subject).contains { normalized($0).contains(normalizedQuery) }
            }
            .sorted { lhs, rhs in
                let lhsRank = matchRank(for: lhs, query: normalizedQuery)
                let rhsRank = matchRank(for: rhs, query: normalizedQuery)
                if lhsRank != rhsRank { return lhsRank < rhsRank }
                return searchSubjectSort(lhs, rhs)
            }

        return SubjectSearchResults(
            subjects: Array(matchingSubjects.prefix(Self.maximumVisibleSearchResults)),
            totalCount: matchingSubjects.count
        )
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

    private func searchableValues(for subject: SubjectSnapshot) -> [String] {
        [subject.characters, subject.slug].compactMap { $0 }
            + subject.meanings.map(\.meaning)
            + subject.auxiliaryMeanings.map(\.meaning)
            + subject.readings.map(\.reading)
            + subject.partsOfSpeech
    }

    private func matchRank(for subject: SubjectSnapshot, query: String) -> Int {
        let values = searchableValues(for: subject).map(normalized)
        if values.contains(query) { return 0 }
        if values.contains(where: { $0.hasPrefix(query) }) { return 1 }
        return 2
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

    private func searchSubjectSort(_ lhs: SubjectSnapshot, _ rhs: SubjectSnapshot) -> Bool {
        let lhsType = subjectTypeOrder(lhs.object)
        let rhsType = subjectTypeOrder(rhs.object)
        if lhsType != rhsType { return lhsType < rhsType }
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
