import Foundation

struct EncodedReviewSession: Sendable {
    let version: Int
    let data: Data
    let savedAt: Date

    init(_ snapshot: ReviewSessionSnapshot, permitsKnownLegacy: Bool = false) throws {
        guard snapshot.version == ReviewSessionSnapshot.currentVersion ||
                (permitsKnownLegacy && ReviewSessionSnapshot.isKnownVersion(snapshot.version)) else {
            throw ReviewMutationError.unsupportedVersion(snapshot.version)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        version = snapshot.version
        data = try encoder.encode(snapshot)
        savedAt = snapshot.savedAt
    }
}

/// The caller awaits encoding and the subsequent commit while retaining its effect lease.
/// Only immutable values cross this boundary; atomic answer/Undo saves keep their transaction.
actor ReviewSessionEncoder {
    func encode(_ snapshot: ReviewSessionSnapshot) throws -> EncodedReviewSession {
        try Task.checkCancellation()
        let encoded = try EncodedReviewSession(snapshot)
        try Task.checkCancellation()
        return encoded
    }
}
