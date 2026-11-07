import CryptoKit
import Foundation

/// Content work stays on this background actor. It never reads SwiftData, a
/// token provider, settings, assignment state or a network/mutation repository.
public actor OfflineReferenceStore {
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

    @discardableResult
    public func publish(
        attempt: OfflineReferenceAttempt, evidence: OfflineReferenceEvidence, subjects: [SubjectData],
        sourceStartedAt: Date, completedAt: Date
    ) throws -> OfflineReferenceReceipt {
        try Task.checkCancellation()
        guard try authority.evidence(for: attempt) == evidence else { throw OfflineReferenceError.evidenceChanged }
        let projected = try OfflineReferenceGeneration.project(subjects, access: evidence.access)
        guard !projected.isEmpty else { throw OfflineReferenceError.invalidSubjects }
        let generation = OfflineReferenceGeneration(
            version: 1, generationID: UUID(), credentialScope: attempt.credentialScope,
            evidence: evidence, subjects: projected
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let bytes = try encoder.encode(generation)
        let receipt = OfflineReferenceReceipt(
            generationID: generation.generationID, credentialScope: attempt.credentialScope, evidence: evidence,
            sourceStartedAt: sourceStartedAt, completedAt: completedAt, downloadedSubjectCount: projected.count,
            sourceSubjectCount: subjects.count, byteCount: bytes.count, digest: Self.digest(bytes)
        )
        try receipt.validate(scope: attempt.credentialScope, userHash: nil, at: completedAt)
        try generation.validate(receipt: receipt)
        try Task.checkCancellation()
        try files.write(receipt.filename, data: bytes)
        guard try files.read(receipt.filename) == bytes else { throw OfflineReferenceError.storageVerificationFailed }
        try Task.checkCancellation()
        try authority.publish(receipt, attempt: attempt)
        return receipt
    }

    public func open(
        credentialScope: String, userIdentityHash: String, at now: Date
    ) throws -> OfflineReferenceReader {
        try Task.checkCancellation()
        let receipt = try authority.receipt(scope: credentialScope, userHash: userIdentityHash, at: now)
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

    private static func digest(_ bytes: Data) -> String {
        SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }
}

public actor OfflineReferenceReader {
    public nonisolated let receipt: OfflineReferenceReceipt
    private let subjects: [SubjectSnapshot]
    private let byID: [Int: SubjectSnapshot]
    private let authority: OfflineReferenceAuthority

    init(receipt: OfflineReferenceReceipt, subjects: [SubjectSnapshot], authority: OfflineReferenceAuthority) {
        self.receipt = receipt
        self.subjects = subjects
        byID = Dictionary(uniqueKeysWithValues: subjects.map { ($0.id, $0) })
        self.authority = authority
    }

    public func subject(id: Int, at now: Date) throws -> SubjectSnapshot? {
        try Task.checkCancellation()
        try authority.validate(receipt, at: now)
        return byID[id]
    }

    public func search(query: String, locale: Locale = .current, at now: Date) throws -> SubjectSearchResults {
        try Task.checkCancellation()
        try authority.validate(receipt, at: now)
        let results = try SubjectSearchMatcher.results(in: subjects, query: query, locale: locale)
        try authority.validate(receipt, at: now)
        return results
    }
}
