import Foundation

public enum SubjectRepositoryError: Error, Equatable, Sendable {
    case accountChanged
}

@MainActor
public final class SubjectRepository: SubjectRepositoryProtocol {
    private enum Constants {
        static let fetchChunkSize = 100
    }

    private let persistenceManager: PersistenceManager
    private let api: WaniKaniAPI?
    private let isCurrentAccount: @MainActor @Sendable () -> Bool

    /// The predicate must retain one captured account revision and reject a released owner.
    public init(
        persistenceManager: PersistenceManager,
        api: WaniKaniAPI? = nil,
        isCurrentAccount: @escaping @MainActor @Sendable () -> Bool
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.subjectRepository)
        self.persistenceManager = persistenceManager
        self.api = api
        self.isCurrentAccount = isCurrentAccount
    }

    public func fetchSubject(id: Int) async throws -> SubjectSnapshot? {
        try requireCurrentAccount()
        if let local = persistenceManager.fetchSubjectSnapshot(id: id) {
            guard persistenceManager.subjectAccess.allows(local.level) else { return nil }
            if shouldRefreshDetail(for: local) {
                try await fetchAndPersist(subjectIDs: [id], allowsNetworkFallback: true)
                try requireCurrentAccount()
                let result = persistenceManager.fetchSubjectSnapshot(id: id) ?? local
                try requireCurrentAccount()
                return persistenceManager.subjectAccess.allows(result.level) ? result : nil
            }
            try requireCurrentAccount()
            return local
        }

        try await fetchAndPersist(subjectIDs: [id])
        try requireCurrentAccount()
        let result = persistenceManager.fetchSubjectSnapshot(id: id)
        try requireCurrentAccount()
        guard let result, persistenceManager.subjectAccess.allows(result.level) else { return nil }
        return result
    }

    public func fetchSubjects(ids: [Int]) async throws -> [SubjectSnapshot] {
        try requireCurrentAccount()
        guard !ids.isEmpty else { return [] }
        let orderedIDs = uniqueInOrder(ids)

        var byID = Dictionary(
            uniqueKeysWithValues: persistenceManager.fetchSubjectSnapshots(ids: orderedIDs).map { ($0.id, $0) }
        )
        let missingIDs = orderedIDs.filter { byID[$0] == nil }
        let initialAccess = persistenceManager.subjectAccess
        let staleIDs = orderedIDs.filter {
            guard let snapshot = byID[$0], initialAccess.allows(snapshot.level) else { return false }
            return shouldRefreshDetail(for: snapshot)
        }
        let idsToFetch = uniqueInOrder(missingIDs + staleIDs)

        if !idsToFetch.isEmpty {
            for chunk in chunked(idsToFetch, size: Constants.fetchChunkSize) {
                try await fetchAndPersist(subjectIDs: chunk)
                try requireCurrentAccount()
            }

            for snapshot in persistenceManager.fetchSubjectSnapshots(ids: idsToFetch) {
                byID[snapshot.id] = snapshot
            }
        }

        try requireCurrentAccount()
        // Account revision can stay the same while sync changes the subscription.
        let access = persistenceManager.subjectAccess
        return orderedIDs.compactMap { byID[$0] }.filter { access.allows($0.level) }
    }

    /// Returns cached subjects under the same owner and cancellation checks as hydrated reads.
    public func fetchCachedSubjects(ids: [Int]) async throws -> [SubjectSnapshot] {
        try requireCurrentAccount()
        let orderedIDs = uniqueInOrder(ids)
        let byID = Dictionary(uniqueKeysWithValues: try persistenceManager.fetchCachedSubjectSnapshots(ids: orderedIDs)
            .map { ($0.id, $0) })
        try requireCurrentAccount()
        let access = persistenceManager.subjectAccess
        return orderedIDs.compactMap { byID[$0] }.filter { access.allows($0.level) }
    }

    private func uniqueInOrder(_ ids: [Int]) -> [Int] {
        var seen: Set<Int> = []
        var ordered: [Int] = []
        ordered.reserveCapacity(ids.count)
        for id in ids where seen.insert(id).inserted {
            ordered.append(id)
        }
        return ordered
    }

    private func chunked(_ ids: [Int], size: Int) -> [[Int]] {
        guard size > 0, !ids.isEmpty else { return [] }

        var chunks: [[Int]] = []
        chunks.reserveCapacity((ids.count + size - 1) / size)

        var index = 0
        while index < ids.count {
            let endIndex = min(index + size, ids.count)
            chunks.append(Array(ids[index..<endIndex]))
            index = endIndex
        }
        return chunks
    }

    private func fetchAndPersist(subjectIDs: [Int], allowsNetworkFallback: Bool = false) async throws {
        try requireCurrentAccount()
        guard let api, !subjectIDs.isEmpty else { return }
        let fetched: [SubjectData]
        do {
            fetched = try await api.getAllSubjects(subjectIDs: subjectIDs)
        } catch {
            try requireCurrentAccount()
            if isCancellation(error) { throw CancellationError() }
            if allowsNetworkFallback && permitsCachedFallback(for: error) { return }
            throw error
        }
        try requireCurrentAccount()
        guard !fetched.isEmpty else { return }
        // No suspension separates ownership validation from this checked MainActor write.
        // Its errors must remain outside the API-only fallback catch above.
        try persistenceManager.saveSubjectsOrThrow(fetched)
    }

    private func requireCurrentAccount() throws {
        try Task.checkCancellation()
        guard isCurrentAccount() else { throw SubjectRepositoryError.accountChanged }
    }

    private func isCancellation(_ error: Error) -> Bool {
        if error is CancellationError || (error as? URLError)?.code == .cancelled { return true }
        if case NetworkError.unknown(let underlying) = error { return isCancellation(underlying) }
        return false
    }

    private func permitsCachedFallback(for error: Error) -> Bool {
        switch error {
        case NetworkError.noConnection, NetworkError.unauthorized,
             NetworkError.rateLimited, NetworkError.serverError,
             NetworkError.decodingFailed, NetworkError.unknown:
            return true
        case is URLError:
            return true
        default:
            // Pagination, endpoint validation, fixture policy and unknown adapter failures escape.
            return false
        }
    }

    private func shouldRefreshDetail(for subject: SubjectSnapshot) -> Bool {
        // Older cached snapshots may exist without newly-added relation/detail fields.
        // Refresh those subjects on-demand so the review details panel can render parity sections.
        switch subject.object {
        case "kanji":
            let hasCoreRelations = !subject.componentSubjectIDs.isEmpty || !subject.amalgamationSubjectIDs.isEmpty
            let hasSimilarity = !subject.visuallySimilarSubjectIDs.isEmpty
            let hasMnemonic = !(subject.meaningMnemonic?.isEmpty ?? true) || !(subject.readingMnemonic?.isEmpty ?? true)
            return !hasCoreRelations && !hasSimilarity && !hasMnemonic
        case "vocabulary", "kana_vocabulary":
            let hasComposition = !subject.componentSubjectIDs.isEmpty
            let hasContext = !subject.contextSentences.isEmpty
            let hasPOS = !subject.partsOfSpeech.isEmpty
            return !hasComposition && !hasContext && !hasPOS
        default:
            return false
        }
    }
}
