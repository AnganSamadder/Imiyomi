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
    var publication: OfflineReferenceReceipt?
    var check: ReferenceCheck?
}

private struct ReferenceAuthorityVersion: Decodable { let version: Int }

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
        }
        catch OfflineReferenceError.unsupportedVersion { throw OfflineReferenceError.unsupportedVersion }
        catch { throw OfflineReferenceError.corrupt }
        guard record.version == 1 else { throw OfflineReferenceError.unsupportedVersion }
        guard OfflineReferenceIdentity.isDigest(record.credentialScope),
              record.publication == nil || (record.publication?.credentialScope == record.credentialScope
                && record.publication?.evidence.epoch == record.epoch) else { throw OfflineReferenceError.corrupt }
        if let resets = record.publication?.evidence.confirmedResets {
            guard Set(resets.map(\.id)).count == resets.count,
                  resets == resets.sorted(by: { $0.id < $1.id }),
                  resets.allSatisfy({ $0.id > 0 && $0.object == "reset" && $0.data.confirmedAt != nil }) else {
                throw OfflineReferenceError.corrupt
            }
        }
        return record
    }

    private func revokedName(_ epoch: UUID) -> String { "\(epoch.uuidString).revoked" }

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
            var record: ReferenceAuthorityRecord
            do {
                record = try readRecord() ?? ReferenceAuthorityRecord(credentialScope: credentialScope, epoch: UUID())
            } catch OfflineReferenceError.corrupt {
                // Preserve unreadable authority; a fresh online traversal can
                // recover it, but no prior permit is inferred from its bytes.
                if let bytes = try files.read(recordName) {
                    try files.write("\(UUID().uuidString).corrupt-authority.json", data: bytes)
                }
                record = ReferenceAuthorityRecord(credentialScope: credentialScope, epoch: UUID())
            }
            if marker != nil, record.credentialScope == credentialScope,
               record.check?.processIdentity == processIdentity,
               let id = record.check?.id, Self.activeChecks.contains(id) { throw OfflineReferenceError.busy }
            let check = ReferenceCheck(id: UUID(), processIdentity: processIdentity, denied: false)
            // Pre-arm independently of the publication pointer. Pointer rollback
            // or a failed denial write cannot erase this interrupted-check gate.
            try checkedWrite(check, name: markerName)
            if marker != nil || record.credentialScope != credentialScope || record.check != nil {
                let floor = record.lastPublicationAt ?? record.publication?.completedAt
                try revokeEpoch(record.epoch)
                record = ReferenceAuthorityRecord(credentialScope: credentialScope, epoch: UUID(), lastPublicationAt: floor)
            }
            record.check = check
            try checkedWrite(record, name: recordName)
            Self.activeChecks.insert(check.id)
            return OfflineReferenceAttempt(id: check.id, credentialScope: credentialScope)
        }
    }

    private func checking(_ attempt: OfflineReferenceAttempt) throws -> ReferenceAuthorityRecord {
        guard let bytes = try files.read(markerName),
              let marker = try? JSONDecoder().decode(ReferenceCheck.self, from: bytes), marker.id == attempt.id,
              marker.processIdentity == processIdentity, let record = try readRecord(),
              record.credentialScope == attempt.credentialScope, record.check?.id == attempt.id,
              record.check?.processIdentity == processIdentity else { throw OfflineReferenceError.accountChanged }
        return record
    }

    private func deny(_ record: inout ReferenceAuthorityRecord) throws {
        record.lastPublicationAt = record.lastPublicationAt ?? record.publication?.completedAt
        try revokeEpoch(record.epoch)
        record.epoch = UUID()
        record.publication = nil
        record.check?.denied = true
    }

    public func observeAccess(_ access: OfflineReferenceAccess, attempt: OfflineReferenceAttempt) throws {
        try locked {
            var record = try checking(attempt)
            if let prior = record.publication?.evidence.access ?? record.check?.access,
               prior.userIdentityHash != access.userIdentityHash || access.level < prior.level
                || access.maximumLevel < prior.maximumLevel {
                try deny(&record)
            }
            record.check?.access = access
            try checkedWrite(record, name: recordName)
        }
    }

    public func observeResetPage(_ resets: [AccountReset], attempt: OfflineReferenceAttempt) throws {
        try locked {
            var record = try checking(attempt)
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

    func publish(_ receipt: OfflineReferenceReceipt, attempt: OfflineReferenceAttempt) throws {
        try locked {
            defer { Self.activeChecks.remove(attempt.id) }
            var record = try checking(attempt)
            guard receipt.credentialScope == record.credentialScope, receipt.evidence.epoch == record.epoch,
                  receipt.evidence.access == record.check?.access,
                  receipt.evidence.confirmedResets == record.check?.confirmedResets else {
                throw OfflineReferenceError.evidenceChanged
            }
            if let floor = record.lastPublicationAt ?? record.publication?.completedAt,
               receipt.completedAt < floor { throw OfflineReferenceError.clockChanged }
            record.lastPublicationAt = receipt.completedAt
            record.publication = receipt
            record.check = nil
            try checkedWrite(record, name: recordName)
            try clearMarker()
        }
    }

    public func finishFailure(_ attempt: OfflineReferenceAttempt, allowPrevious: Bool, at now: Date) throws {
        try locked {
            defer { Self.activeChecks.remove(attempt.id) }
            var record = try checking(attempt)
            let previousIsUsable = record.publication.map {
                (try? $0.validate(scope: attempt.credentialScope, userHash: nil, at: now)) != nil
            } ?? false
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
            guard var record = try readRecord() else { return }
            let previousCheck = record.check?.id
            defer { if let previousCheck { Self.activeChecks.remove(previousCheck) } }
            let check = ReferenceCheck(id: UUID(), processIdentity: processIdentity, denied: true)
            try checkedWrite(check, name: markerName)
            record.check = check
            try deny(&record)
            record.check = nil
            try checkedWrite(record, name: recordName)
            try clearMarker()
        }
    }

    func receipt(scope: String, userHash: String?, at now: Date) throws -> OfflineReferenceReceipt {
        try locked {
            guard try files.read(markerName) == nil else { throw OfflineReferenceError.busy }
            guard let record = try readRecord(), record.check == nil, let receipt = record.publication else {
                throw OfflineReferenceError.unavailable
            }
            guard try files.read(revokedName(receipt.evidence.epoch)) == nil else {
                throw OfflineReferenceError.accessDenied
            }
            if let floor = record.lastPublicationAt, now < floor { throw OfflineReferenceError.clockChanged }
            try receipt.validate(scope: scope, userHash: userHash, at: now)
            return receipt
        }
    }

    func validate(_ held: OfflineReferenceReceipt, at now: Date) throws {
        let current = try receipt(scope: held.credentialScope, userHash: held.evidence.access.userIdentityHash, at: now)
        guard current.evidence.epoch == held.evidence.epoch else { throw OfflineReferenceError.accountChanged }
        try held.validate(scope: held.credentialScope, userHash: nil, at: now)
    }

    /// Legacy display-only caches keep their old admission rules until a new
    /// authority record exists. An armed/corrupt/revoked record forbids fallback.
    public func permitsLegacyPreview(credentialScope: String, at now: Date) -> Bool {
        do {
            let hasRecord = try locked { try files.read(recordName) != nil || files.read(markerName) != nil }
            guard hasRecord else { return true }
            _ = try receipt(scope: credentialScope, userHash: nil, at: now)
            return true
        } catch { return false }
    }
}
