import CryptoKit
import Foundation

/// Content work stays on this background actor. It never reads SwiftData, a
/// token provider, settings, assignment state or a network/mutation repository.
public actor OfflineReferenceStore {
    // Serialize artifact creation/pruning across store instances. Authority
    // checks keep their separate short lock; UI admission never takes this one.
    private static let publicationLock = NSLock()
    public nonisolated let authority: OfflineReferenceAuthority
    private let files: any OfflineReferenceFiles

    public init(directory: URL) {
        let files = LocalOfflineReferenceFiles(directory: directory)
        self.files = files
        authority = OfflineReferenceAuthority(files: files)
    }

    init(files: any OfflineReferenceFiles, processIdentity: UUID? = nil) {
        self.files = files
        authority = OfflineReferenceAuthority(files: files, processIdentity: processIdentity)
    }

    public static func production() throws -> OfflineReferenceStore {
        guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else {
            throw OfflineReferenceError.unavailable
        }
        return OfflineReferenceStore(
            directory: support.appendingPathComponent("OfflineReference-v1", isDirectory: true))
    }

    /// A partial refresh can reveal restrictions before the next page fails.
    /// Compare IDs off the UI actor, outside the authority lock. If the prior
    /// download cannot be verified, it cannot prove the restricted IDs are absent.
    func requiresRevocation(restrictedIDs: Set<Int>, attempt: OfflineReferenceAttempt) throws -> Bool {
        guard !restrictedIDs.isEmpty,
              let previous = try authority.previousPublication(for: attempt) else { return false }
        guard let ids = publishedIDs(previous) else { return true }
        return !ids.isDisjoint(with: restrictedIDs)
    }

    private func publishedIDs(_ previous: OfflineReferenceReceipt) -> Set<Int>? {
        struct Index: Decodable {
            struct Entry: Decodable { let id: Int }
            let subjects: [Entry]
        }
        guard let bytes = try? files.read(previous.filename), bytes.count == previous.byteCount,
              Self.digest(bytes) == previous.digest,
              let index = try? JSONDecoder().decode(Index.self, from: bytes),
              index.subjects.count == previous.downloadedSubjectCount else {
            return nil
        }
        return Set(index.subjects.map(\.id))
    }

    @discardableResult
    public func publish(
        attempt: OfflineReferenceAttempt, evidence: OfflineReferenceEvidence, subjects: [SubjectData],
        sourceStartedAt: Date, completedAt: Date
    ) throws -> OfflineReferenceReceipt {
        let prepared = try preparePublication(
            attempt: attempt, evidence: evidence, subjects: subjects,
            sourceStartedAt: sourceStartedAt, completedAt: completedAt
        )
        try publish(prepared)
        return prepared.receipt
    }

    // Keep the validated payload private until all live sync writes succeed.
    // Indices refer to the original traversal, never the sorted, text-only copy.
    struct PreparedPublication: Sendable {
        fileprivate let attempt: OfflineReferenceAttempt
        fileprivate let receipt: OfflineReferenceReceipt
        fileprivate let bytes: Data
        fileprivate let previousFilename: String?
        let currentKanjiIndices: [Int]
    }

    // A failed denial write must never be treated like a failed payload write.
    struct RevocationFailure: Error {
        let cause: Error
    }

    func preparePublication(
        attempt: OfflineReferenceAttempt, evidence: OfflineReferenceEvidence, subjects: [SubjectData],
        sourceStartedAt: Date, completedAt: Date
    ) throws -> PreparedPublication {
        try Task.checkCancellation()
        guard try authority.evidence(for: attempt) == evidence else { throw OfflineReferenceError.evidenceChanged }
        let previous = try authority.previousPublication(for: attempt)
        let (projected, indices) = try OfflineReferenceGeneration.project(subjects, access: evidence.access)
        guard !projected.isEmpty else { throw OfflineReferenceError.invalidSubjects }
        // Readers may pin earlier definitions only while every previously
        // visible ID is still present. A removal must break the entire chain
        // before a later failure can preserve the replacement's authority.
        var publicationEvidence = evidence
        if let previous, publishedIDs(previous)?.isSubset(of: projected.lazy.map(\.id)) != true {
            try Task.checkCancellation()
            do {
                publicationEvidence = try authority.revokePreviousPublication(for: attempt, matching: evidence)
            } catch {
                throw RevocationFailure(cause: error)
            }
        }
        let generation = OfflineReferenceGeneration(
            version: 1, generationID: UUID(), credentialScope: attempt.credentialScope,
            evidence: publicationEvidence, subjects: projected
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let bytes = try encoder.encode(generation)
        let receipt = OfflineReferenceReceipt(
            generationID: generation.generationID, credentialScope: attempt.credentialScope,
            evidence: publicationEvidence,
            sourceStartedAt: sourceStartedAt, completedAt: completedAt, downloadedSubjectCount: projected.count,
            sourceSubjectCount: subjects.count, verifiedCatalogCount: subjects.count,
            byteCount: bytes.count, digest: Self.digest(bytes)
        )
        try receipt.validate(scope: attempt.credentialScope, userHash: nil, at: completedAt)
        try generation.validate(receipt: receipt)
        try Task.checkCancellation()
        // The attempt can be revoked while the complete catalog is encoded.
        guard try authority.evidence(for: attempt) == receipt.evidence else { throw OfflineReferenceError.evidenceChanged }
        return PreparedPublication(
            attempt: attempt, receipt: receipt, bytes: bytes,
            previousFilename: previous?.filename, currentKanjiIndices: indices
        )
    }

    func publish(_ prepared: PreparedPublication) throws {
        Self.publicationLock.lock()
        defer { Self.publicationLock.unlock() }
        try Task.checkCancellation()
        let (attempt, receipt, bytes) = (prepared.attempt, prepared.receipt, prepared.bytes)
        guard try authority.evidence(for: attempt) == receipt.evidence else { throw OfflineReferenceError.evidenceChanged }
        try files.write(receipt.filename, data: bytes)
        guard try files.read(receipt.filename) == bytes else { throw OfflineReferenceError.storageVerificationFailed }
        try Task.checkCancellation()
        try authority.publish(receipt, attempt: attempt)
        pruneSupersededPayloads(keeping: Set([receipt.filename, prepared.previousFilename].compactMap { $0 }))
    }

    public func open(
        credentialScope: String, userIdentityHash: String, at now: Date
    ) throws -> OfflineReferenceReader {
        Self.publicationLock.lock()
        defer { Self.publicationLock.unlock() }
        try Task.checkCancellation()
        let receipt = try authority.definitionReceipt(
            credentialScope: credentialScope, userIdentityHash: userIdentityHash, at: now
        )
        guard let bytes = try files.read(receipt.filename), bytes.count == receipt.byteCount,
            Self.digest(bytes) == receipt.digest
        else { throw OfflineReferenceError.corrupt }
        let generation: OfflineReferenceGeneration
        do { generation = try JSONDecoder().decode(OfflineReferenceGeneration.self, from: bytes) } catch {
            throw OfflineReferenceError.corrupt
        }
        try generation.validate(receipt: receipt)
        try Task.checkCancellation()
        try authority.validate(receipt, at: now)
        return OfflineReferenceReader(receipt: receipt, subjects: generation.subjects, authority: authority)
    }

    private func pruneSupersededPayloads(keeping retained: Set<String>) {
        guard let names = try? files.payloadFilenames() else { return }
        for name in names where !retained.contains(name) {
            guard let bytes = try? files.read(name),
                  let generation = try? JSONDecoder().decode(OfflineReferenceGeneration.self, from: bytes),
                  generation.version == 1,
                  name == "\(generation.generationID.uuidString).reference.json" else { continue }
            // Unknown/corrupt entries remain evidence. Failed deletion never
            // invalidates the new publication; a later publication retries it.
            try? files.remove(name)
        }
    }

    private static func digest(_ bytes: Data) -> String {
        SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }
}

public actor OfflineReferenceReader {
    public nonisolated let receipt: OfflineReferenceReceipt
    private let subjects: [SubjectSnapshot]
    private let byID: [Int: SubjectSnapshot]
    private let authority: OfflineReferenceAuthority
    private let paginator = SubjectSearchPaginator()

    init(receipt: OfflineReferenceReceipt, subjects: [SubjectSnapshot], authority: OfflineReferenceAuthority) {
        self.receipt = receipt
        self.subjects = subjects
        byID = Dictionary(uniqueKeysWithValues: subjects.map { ($0.id, $0) })
        self.authority = authority
    }

    public func validateAccess(at now: Date) throws {
        try Task.checkCancellation()
        try authority.validate(receipt, at: now)
    }

    public func subjects(ids: [Int], at now: Date) throws -> [SubjectSnapshot] {
        try Task.checkCancellation()
        try authority.validate(receipt, at: now)
        let values = ids.compactMap { byID[$0] }
        try authority.validate(receipt, at: now)
        return values
    }

    public func subject(id: Int, at now: Date) throws -> SubjectSnapshot? {
        try Task.checkCancellation()
        try authority.validate(receipt, at: now)
        return byID[id]
    }

    public func search(query: String, locale: Locale = .current, at now: Date) async throws -> SubjectSearchResults {
        try Task.checkCancellation()
        try authority.validate(receipt, at: now)
        await paginator.invalidate()
        try Task.checkCancellation()
        try authority.validate(receipt, at: now)
        let results = try SubjectSearchMatcher.results(in: subjects, query: query, locale: locale)
        try authority.validate(receipt, at: now)
        return results
    }

    public func searchPage(query: String, filter: SubjectSearchFilter = .all,
                           locale: Locale = .current,
                           after cursor: SubjectSearchCursor? = nil,
                           at now: Date) async throws -> SubjectSearchResults {
        try Task.checkCancellation()
        try authority.validate(receipt, at: now)
        let content = try SubjectSearchProjection(subjects: subjects, sourceGeneration: receipt.generationID)
        let result = try await paginator.page(in: content, query: query, filter: filter, locale: locale, after: cursor)
        try Task.checkCancellation()
        try authority.validate(receipt, at: now)
        return result
    }
}
