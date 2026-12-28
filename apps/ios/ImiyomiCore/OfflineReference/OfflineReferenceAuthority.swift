import Foundation

public struct OfflineReferenceAttempt: Sendable {
    let id: UUID
    let credentialScope: String
}

private struct ReferenceCheck: Codable {
    let id: UUID
    let processIdentity: UUID
    var denied: Bool
    var access: OfflineReferenceAccess?
    var confirmedResets: [AccountReset]?
}

private struct ReferenceAuthorityRecord: Codable {
    var version = 1
    var credentialScope: String
    var epoch: UUID
    var lastPublicationAt: Date?
    var legacyPreviewAllowed: Bool?
    var publication: OfflineReferenceReceipt?
    var check: ReferenceCheck?
}

private struct ReferenceAuthorityVersion: Decodable { let version: Int }

private struct ReferenceEpochRecord: Codable {
    var version = 1
    let epoch: UUID
    let lastPublicationAt: Date?
}

/// Small checked authority writes are serialized across every instance in this
/// process. Large generation encoding/reads never hold this lock or run here.
public final class OfflineReferenceAuthority: @unchecked Sendable {
    private static let lock = NSLock()
    private static let processIdentity = UUID()
    private static var activeChecks: Set<UUID> = []
    private let files: any OfflineReferenceFiles
    private let processIdentity: UUID
    private let recordName = "authority-v1.json"
    private let markerName = "authority-check.json"
    private let epochName = "access-epoch-v1.json"

    init(files: any OfflineReferenceFiles, processIdentity: UUID? = nil) {
        self.files = files
        self.processIdentity = processIdentity ?? Self.processIdentity
    }

    private func locked<T>(_ operation: () throws -> T) rethrows -> T {
        Self.lock.lock()
        defer { Self.lock.unlock() }
        return try operation()
    }

    private func checkedWrite<T: Encodable>(_ value: T, name: String) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let bytes = try encoder.encode(value)
        try files.write(name, data: bytes)
        guard try files.read(name) == bytes else { throw OfflineReferenceError.storageVerificationFailed }
    }

    private func readRecord() throws -> ReferenceAuthorityRecord? {
        guard let bytes = try files.read(recordName) else { return nil }
        let record: ReferenceAuthorityRecord
        do {
            let version = try JSONDecoder().decode(ReferenceAuthorityVersion.self, from: bytes)
            guard version.version == 1 else { throw OfflineReferenceError.unsupportedVersion }
            record = try JSONDecoder().decode(ReferenceAuthorityRecord.self, from: bytes)
        } catch OfflineReferenceError.unsupportedVersion { throw OfflineReferenceError.unsupportedVersion } catch {
            throw OfflineReferenceError.corrupt
        }
        guard record.version == 1 else { throw OfflineReferenceError.unsupportedVersion }
        guard OfflineReferenceIdentity.isDigest(record.credentialScope),
            record.publication == nil
                || (record.publication?.credentialScope == record.credentialScope
                    && record.publication?.evidence.epoch == record.epoch)
        else { throw OfflineReferenceError.corrupt }
        if let resets = record.publication?.evidence.confirmedResets {
            guard Set(resets.map(\.id)).count == resets.count,
                resets == resets.sorted(by: { $0.id < $1.id }),
                resets.allSatisfy({ $0.id > 0 && $0.object == "reset" && $0.data.confirmedAt != nil })
            else {
                throw OfflineReferenceError.corrupt
            }
        }
        return record
    }

    private func revokedName(_ epoch: UUID) -> String { "\(epoch.uuidString).revoked" }

    private func readEpoch() throws -> ReferenceEpochRecord? {
        guard let bytes = try files.read(epochName) else { return nil }
        do {
            let version = try JSONDecoder().decode(ReferenceAuthorityVersion.self, from: bytes)
            guard version.version == 1 else { throw OfflineReferenceError.unsupportedVersion }
            return try JSONDecoder().decode(ReferenceEpochRecord.self, from: bytes)
        } catch OfflineReferenceError.unsupportedVersion { throw OfflineReferenceError.unsupportedVersion } catch {
            throw OfflineReferenceError.corrupt
        }
    }

    private func publicationFloor(_ record: ReferenceAuthorityRecord, epoch: ReferenceEpochRecord?) -> Date? {
        [record.lastPublicationAt, record.publication?.completedAt, epoch?.lastPublicationAt].compactMap { $0 }.max()
    }

    private func revokeEpoch(_ epoch: UUID) throws {
        let bytes = Data("revoked-v1".utf8)
        try files.write(revokedName(epoch), data: bytes)
        guard try files.read(revokedName(epoch)) == bytes else { throw OfflineReferenceError.storageVerificationFailed }
    }

    private func clearMarker() throws {
        try files.remove(markerName)
        guard try files.read(markerName) == nil else { throw OfflineReferenceError.storageVerificationFailed }
    }

    public func begin(credentialScope: String) throws -> OfflineReferenceAttempt {
        try locked {
            guard OfflineReferenceIdentity.isDigest(credentialScope) else { throw OfflineReferenceError.accountChanged }
            let marker = try files.read(markerName)
            let hadEpoch = try files.read(epochName) != nil
            var record: ReferenceAuthorityRecord
            do {
                record = try readRecord() ?? ReferenceAuthorityRecord(
                    credentialScope: credentialScope, epoch: UUID(),
                    legacyPreviewAllowed: marker == nil && !hadEpoch
                )
            } catch OfflineReferenceError.corrupt {
                // Preserve unreadable authority; a fresh online traversal can
                // recover it, but no prior permit is inferred from its bytes.
                if let bytes = try files.read(recordName) {
                    try files.write("\(UUID().uuidString).corrupt-authority.json", data: bytes)
                }
                record = ReferenceAuthorityRecord(credentialScope: credentialScope, epoch: UUID())
            }
            let epoch: ReferenceEpochRecord?
            do { epoch = try readEpoch() } catch OfflineReferenceError.corrupt {
                if let bytes = try files.read(epochName) {
                    try files.write("\(UUID().uuidString).corrupt-epoch.json", data: bytes)
                }
                epoch = nil
            }
            if marker != nil, record.credentialScope == credentialScope,
                record.check?.processIdentity == processIdentity,
                let id = record.check?.id, Self.activeChecks.contains(id) {
                throw OfflineReferenceError.busy
            }
            let check = ReferenceCheck(id: UUID(), processIdentity: processIdentity, denied: false)
            // Pre-arm independently of the publication pointer. Pointer rollback
            // or a failed denial write cannot erase this interrupted-check gate.
            try checkedWrite(check, name: markerName)
            let floor = publicationFloor(record, epoch: epoch)
            let epochMismatch = epoch == nil ? record.publication != nil : epoch?.epoch != record.epoch
            if marker != nil || record.credentialScope != credentialScope || record.check != nil || epochMismatch {
                try revokeEpoch(record.epoch)
                if let epoch, epoch.epoch != record.epoch { try revokeEpoch(epoch.epoch) }
                record = ReferenceAuthorityRecord(
                    credentialScope: credentialScope, epoch: UUID(), lastPublicationAt: floor)
            }
            try checkedWrite(ReferenceEpochRecord(epoch: record.epoch, lastPublicationAt: floor), name: epochName)
            record.check = check
            try checkedWrite(record, name: recordName)
            Self.activeChecks.insert(check.id)
            return OfflineReferenceAttempt(id: check.id, credentialScope: credentialScope)
        }
    }

}

extension OfflineReferenceAuthority {
    private func expiryNarrows(from prior: OfflineReferenceAccess, to next: OfflineReferenceAccess) -> Bool {
        guard let nextEnd = next.expiresAt else { return false }
        guard let priorEnd = prior.expiresAt else { return true }
        return nextEnd < priorEnd
    }

    private func checking(_ attempt: OfflineReferenceAttempt) throws -> ReferenceAuthorityRecord {
        guard let bytes = try files.read(markerName),
            let marker = try? JSONDecoder().decode(ReferenceCheck.self, from: bytes), marker.id == attempt.id,
            marker.processIdentity == processIdentity, let record = try readRecord(),
            record.credentialScope == attempt.credentialScope, record.check?.id == attempt.id,
            record.check?.processIdentity == processIdentity
        else { throw OfflineReferenceError.accountChanged }
        return record
    }

    private func deny(_ record: inout ReferenceAuthorityRecord) throws {
        record.lastPublicationAt = publicationFloor(record, epoch: try readEpoch())
        try revokeEpoch(record.epoch)
        record.epoch = UUID()
        try checkedWrite(
            ReferenceEpochRecord(epoch: record.epoch, lastPublicationAt: record.lastPublicationAt), name: epochName)
        record.publication = nil
        record.legacyPreviewAllowed = false
        record.check?.denied = true
    }

    public func observeAccess(_ access: OfflineReferenceAccess, attempt: OfflineReferenceAttempt) throws {
        try locked {
            var record = try checking(attempt)
            record.legacyPreviewAllowed = false
            if let prior = record.publication?.evidence.access ?? record.check?.access,
                prior.userIdentityHash != access.userIdentityHash || access.level < prior.level
                    || access.maximumLevel < prior.maximumLevel || expiryNarrows(from: prior, to: access) {
                try deny(&record)
            }
            record.check?.access = access
            try checkedWrite(record, name: recordName)
        }
    }

    public func observeResetPage(_ resets: [AccountReset], attempt: OfflineReferenceAttempt) throws {
        try locked {
            var record = try checking(attempt)
            record.legacyPreviewAllowed = false
            if let prior = record.publication?.evidence.confirmedResets {
                let byID = Dictionary(uniqueKeysWithValues: prior.map { ($0.id, $0) })
                if resets.contains(where: { $0.data.confirmedAt != nil && byID[$0.id] != $0 }) {
                    try deny(&record)
                }
            }
            try checkedWrite(record, name: recordName)
        }
    }

    public func completeResetScan(_ resets: [AccountReset], attempt: OfflineReferenceAttempt) throws {
        try locked {
            var record = try checking(attempt)
            record.legacyPreviewAllowed = false
            let confirmed = resets.filter { $0.data.confirmedAt != nil }.sorted { $0.id < $1.id }
            guard Set(resets.map(\.id)).count == resets.count else { throw OfflineReferenceError.corrupt }
            if let prior = record.publication?.evidence.confirmedResets, prior != confirmed { try deny(&record) }
            record.check?.confirmedResets = confirmed
            try checkedWrite(record, name: recordName)
        }
    }

    public func evidence(for attempt: OfflineReferenceAttempt) throws -> OfflineReferenceEvidence {
        try locked {
            let record = try checking(attempt)
            guard let access = record.check?.access, let resets = record.check?.confirmedResets else {
                throw OfflineReferenceError.accessDenied
            }
            return OfflineReferenceEvidence(access: access, confirmedResets: resets, epoch: record.epoch)
        }
    }

    func previousPublication(for attempt: OfflineReferenceAttempt) throws -> OfflineReferenceReceipt? {
        try locked { try checking(attempt).publication }
    }

    func revokePreviousPublication(
        for attempt: OfflineReferenceAttempt, matching evidence: OfflineReferenceEvidence
    ) throws -> OfflineReferenceEvidence {
        try locked {
            var record = try checking(attempt)
            guard record.publication != nil, record.epoch == evidence.epoch,
                  record.check?.access == evidence.access, record.check?.confirmedResets == evidence.confirmedResets
            else { throw OfflineReferenceError.evidenceChanged }
            try deny(&record)
            try checkedWrite(record, name: recordName)
            return OfflineReferenceEvidence(
                access: evidence.access, confirmedResets: evidence.confirmedResets, epoch: record.epoch
            )
        }
    }

    func publish(_ receipt: OfflineReferenceReceipt, attempt: OfflineReferenceAttempt) throws {
        try locked {
            defer { Self.activeChecks.remove(attempt.id) }
            var record = try checking(attempt)
            guard receipt.credentialScope == record.credentialScope, receipt.evidence.epoch == record.epoch,
                receipt.evidence.access == record.check?.access,
                receipt.evidence.confirmedResets == record.check?.confirmedResets
            else {
                throw OfflineReferenceError.evidenceChanged
            }
            let epoch = try readEpoch()
            guard epoch?.epoch == record.epoch else { throw OfflineReferenceError.accountChanged }
            if let floor = publicationFloor(record, epoch: epoch),
                receipt.completedAt < floor {
                throw OfflineReferenceError.clockChanged
            }
            record.lastPublicationAt = receipt.completedAt
            try checkedWrite(
                ReferenceEpochRecord(epoch: record.epoch, lastPublicationAt: receipt.completedAt), name: epochName)
            record.publication = receipt
            record.legacyPreviewAllowed = false
            record.check = nil
            try checkedWrite(record, name: recordName)
            try clearMarker()
        }
    }

    public func finishFailure(_ attempt: OfflineReferenceAttempt, allowPrevious: Bool, at now: Date) throws {
        try locked {
            defer { Self.activeChecks.remove(attempt.id) }
            var record = try checking(attempt)
            let previousIsUsable =
                record.publication.map {
                    (try? $0.validate(scope: attempt.credentialScope, userHash: nil, at: now)) != nil
                } ?? (record.legacyPreviewAllowed == true && record.check?.access == nil
                && record.check?.confirmedResets == nil)
            if !allowPrevious || record.check?.denied != false || !previousIsUsable {
                try deny(&record)
            }
            record.check = nil
            try checkedWrite(record, name: recordName)
            try clearMarker()
        }
    }

    /// Revoke before account cleanup. Failure after the checked marker is armed
    /// leaves admission blocked even when credential or cache deletion also fails.
    public func revoke() throws {
        try locked {
            let check = ReferenceCheck(id: UUID(), processIdentity: processIdentity, denied: true)
            try checkedWrite(check, name: markerName)
            let rawEpoch = try files.read(epochName)
            let record: ReferenceAuthorityRecord?
            do { record = try readRecord() } catch OfflineReferenceError.corrupt {
                record = nil
            } catch OfflineReferenceError.unsupportedVersion { return }
            let epoch: ReferenceEpochRecord?
            do { epoch = try readEpoch() } catch OfflineReferenceError.corrupt {
                epoch = nil
            } catch OfflineReferenceError.unsupportedVersion { return }
            let previousCheck = record?.check?.id
            defer { if let previousCheck { Self.activeChecks.remove(previousCheck) } }
            if var record, epoch?.epoch == record.epoch || rawEpoch == nil {
                record.check = check
                try deny(&record)
                record.check = nil
                try checkedWrite(record, name: recordName)
                try clearMarker()
            } else {
                // Unknown pointer bytes stay untouched. Advance the independent
                // epoch and retain the checked deny marker for online recovery.
                if let record { try revokeEpoch(record.epoch) }
                if let epoch { try revokeEpoch(epoch.epoch) }
                let floor = record.map { publicationFloor($0, epoch: epoch) } ?? epoch?.lastPublicationAt
                try checkedWrite(ReferenceEpochRecord(epoch: UUID(), lastPublicationAt: floor), name: epochName)
            }
        }
    }

    func receipt(scope: String, userHash: String?, at now: Date) throws -> OfflineReferenceReceipt {
        try locked {
            guard try files.read(markerName) == nil else { throw OfflineReferenceError.busy }
            guard let record = try readRecord(), record.check == nil, let receipt = record.publication else {
                throw OfflineReferenceError.unavailable
            }
            let epoch = try readEpoch()
            guard epoch?.epoch == record.epoch else { throw OfflineReferenceError.accessDenied }
            guard try files.read(revokedName(receipt.evidence.epoch)) == nil else {
                throw OfflineReferenceError.accessDenied
            }
            if let floor = publicationFloor(record, epoch: epoch), now < floor {
                throw OfflineReferenceError.clockChanged
            }
            try receipt.validate(scope: scope, userHash: userHash, at: now)
            return receipt
        }
    }

    /// Read-only admission is independent of study authorization. Older
    /// receipts remain decodable but need one complete sync before browsing.
    public func definitionReceipt(
        credentialScope: String, userIdentityHash: String, at now: Date,
        matching held: OfflineReferenceReceipt? = nil
    ) throws -> OfflineReferenceReceipt {
        let current = try receipt(scope: credentialScope, userHash: userIdentityHash, at: now)
        guard current.verifiedCatalogCount == current.sourceSubjectCount else {
            throw OfflineReferenceError.accessDenied
        }
        if let held {
            guard current.evidence.epoch == held.evidence.epoch else { throw OfflineReferenceError.accountChanged }
            guard held.verifiedCatalogCount == held.sourceSubjectCount else { throw OfflineReferenceError.accessDenied }
            try held.validate(scope: credentialScope, userHash: userIdentityHash, at: now)
        }
        return current
    }

    func validate(_ held: OfflineReferenceReceipt, at now: Date) throws {
        _ = try definitionReceipt(
            credentialScope: held.credentialScope, userIdentityHash: held.evidence.access.userIdentityHash,
            at: now, matching: held
        )
    }

    public func publishedMaximumLevel(credentialScope: String, userIdentityHash: String, at now: Date) throws -> Int {
        try receipt(scope: credentialScope, userHash: userIdentityHash, at: now).evidence.access.maximumLevel
    }

    /// Legacy previews remain display-only. An ordinary first-request failure
    /// can preserve their admission, but any new authority observation closes it.
    public func permitsLegacyPreview(credentialScope: String, at now: Date) -> Bool {
        (try? validateLegacyPreviewAdmission(credentialScope: credentialScope, at: now)) != nil
    }

    /// A denied publication is distinct from a never-downloaded reference.
    /// Callers can explain expiry, future formats and verification precisely.
    public func validateLegacyPreviewAdmission(credentialScope: String, at now: Date) throws {
        guard OfflineReferenceIdentity.isDigest(credentialScope) else { throw OfflineReferenceError.accountChanged }
        let legacyAllowed = try locked {
            guard try files.read(markerName) == nil else { return false }
            guard let record = try readRecord() else { return try readEpoch() == nil }
            guard record.credentialScope == credentialScope else { throw OfflineReferenceError.accountChanged }
            guard record.check == nil,
                  record.publication == nil, record.legacyPreviewAllowed == true,
                  record.lastPublicationAt == nil, let epoch = try readEpoch(),
                  epoch.epoch == record.epoch, epoch.lastPublicationAt == nil else { return false }
            return try files.read(revokedName(record.epoch)) == nil
        }
        if legacyAllowed { return }
        do {
            _ = try receipt(scope: credentialScope, userHash: nil, at: now)
        } catch OfflineReferenceError.unavailable { throw OfflineReferenceError.accessDenied }
    }
}
