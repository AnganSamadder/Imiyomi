import CryptoKit
import Foundation

public enum OfflineReferenceError: Error, Equatable, Sendable {
    case unavailable
    case corrupt
    case unsupportedVersion
    case accountChanged
    case busy
    case accessDenied
    case expired
    case clockChanged
    case evidenceChanged
    case invalidSubjects
    case storageVerificationFailed
    case pendingMutations
}

public enum OfflineReferenceIdentity {
    public static func digest(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func isDigest(_ value: String) -> Bool {
        value.count == 64 && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
}

public struct OfflineReferenceAccess: Codable, Equatable, Sendable {
    public let userIdentityHash: String
    public let level: Int
    public let maximumLevel: Int
    public let expiresAt: Date?

    public init(user: User, observedAt: Date) throws {
        let subscription = user.subscription
        guard !user.id.isEmpty, (1...60).contains(user.level),
            (1...60).contains(subscription.maxLevelGranted), observedAt.timeIntervalSince1970.isFinite
        else {
            throw OfflineReferenceError.accessDenied
        }
        switch subscription.type {
        case .free:
            guard subscription.maxLevelGranted <= 3, subscription.periodEndsAt == nil else {
                throw OfflineReferenceError.accessDenied
            }
            expiresAt = nil
        case .lifetime:
            guard subscription.active, subscription.periodEndsAt == nil else {
                throw OfflineReferenceError.accessDenied
            }
            expiresAt = nil
        case .recurring:
            if subscription.active {
                guard let end = subscription.periodEndsAt, end > observedAt,
                    end.timeIntervalSince1970.isFinite
                else { throw OfflineReferenceError.accessDenied }
                expiresAt = end
            } else {
                guard subscription.maxLevelGranted <= 3 else { throw OfflineReferenceError.accessDenied }
                expiresAt = nil
            }
        }
        userIdentityHash = OfflineReferenceIdentity.digest(user.id)
        level = user.level
        maximumLevel = subscription.maxLevelGranted
    }

    func permits(_ subject: SubjectData) -> Bool {
        let (level, hiddenAt) = switch subject.data {
        case .radical(let value): (value.level, value.hiddenAt)
        case .kanji(let value): (value.level, value.hiddenAt)
        case .vocabulary(let value): (value.level, value.hiddenAt)
        }
        return hiddenAt == nil && level > 0 && level <= maximumLevel
    }

    func validate(at now: Date) throws {
        guard OfflineReferenceIdentity.isDigest(userIdentityHash), (1...60).contains(level),
            (1...60).contains(maximumLevel), now.timeIntervalSince1970.isFinite
        else {
            throw OfflineReferenceError.accessDenied
        }
        if let expiresAt, now >= expiresAt { throw OfflineReferenceError.expired }
    }
}

public struct OfflineReferenceEvidence: Codable, Equatable, Sendable {
    public let access: OfflineReferenceAccess
    public let confirmedResets: [AccountReset]
    public let epoch: UUID
}

public struct OfflineReferenceReceipt: Codable, Equatable, Sendable {
    public let generationID: UUID
    public let credentialScope: String
    public let evidence: OfflineReferenceEvidence
    public let sourceStartedAt: Date
    public let completedAt: Date
    public let downloadedSubjectCount: Int
    public let sourceSubjectCount: Int
    // Absent on inherited downloads, whose pagination and subsequent
    // visibility changes were never checked by the library.
    let verifiedCatalogCount: Int?
    let byteCount: Int
    let digest: String

    var filename: String { "\(generationID.uuidString).reference.json" }

    func validate(scope: String, userHash: String?, at now: Date) throws {
        guard credentialScope == scope, OfflineReferenceIdentity.isDigest(scope),
            userHash == nil || userHash == evidence.access.userIdentityHash
        else {
            throw OfflineReferenceError.accountChanged
        }
        guard sourceStartedAt <= completedAt, downloadedSubjectCount > 0,
            downloadedSubjectCount <= sourceSubjectCount, sourceSubjectCount <= 25_000,
            byteCount > 0, byteCount <= 64 * 1024 * 1024, OfflineReferenceIdentity.isDigest(digest)
        else {
            throw OfflineReferenceError.corrupt
        }
        guard now >= completedAt else { throw OfflineReferenceError.clockChanged }
        try evidence.access.validate(at: now)
    }
}

struct OfflineReferenceGeneration: Codable, Sendable {
    let version: Int
    let generationID: UUID
    let credentialScope: String
    let evidence: OfflineReferenceEvidence
    let subjects: [SubjectSnapshot]

    static func project(
        _ source: [SubjectData], access: OfflineReferenceAccess
    ) throws -> (subjects: [SubjectSnapshot], currentKanjiIndices: [Int]) {
        guard !source.isEmpty, source.count <= 25_000, Set(source.map(\.id)).count == source.count else {
            throw OfflineReferenceError.invalidSubjects
        }
        var currentKanjiIndices = [Int]()
        let subjects = try source.enumerated().compactMap { index, value -> SubjectSnapshot? in
            let subject = SubjectSnapshot(subject: value)
            guard subject.id > 0, SubjectType(rawValue: subject.object) != nil,
                (1...60).contains(subject.level)
            else { throw OfflineReferenceError.invalidSubjects }
            guard access.permits(value) else { return nil }
            guard !subject.slug.isEmpty, subject.acceptedMeanings.contains(where: { !$0.isEmpty }),
                subject.object == "radical" || !(subject.characters ?? "").isEmpty,
                ["radical", "kana_vocabulary"].contains(subject.object)
                    || subject.acceptedReadings.contains(where: { !$0.isEmpty })
            else {
                throw OfflineReferenceError.invalidSubjects
            }
            if subject.level == access.level, subject.object == SubjectType.kanji.rawValue {
                currentKanjiIndices.append(index)
            }
            // URLs describe remote resources, not downloaded files. The first
            // reference generation deliberately includes no external assets.
            return SubjectSnapshot(
                id: subject.id, object: subject.object, characters: subject.characters, slug: subject.slug,
                level: subject.level, lessonPosition: subject.lessonPosition, meanings: subject.meanings,
                readings: subject.readings, meaningMnemonic: subject.meaningMnemonic, meaningHint: subject.meaningHint,
                readingMnemonic: subject.readingMnemonic, readingHint: subject.readingHint,
                auxiliaryMeanings: subject.auxiliaryMeanings, contextSentences: subject.contextSentences,
                componentSubjectIDs: subject.componentSubjectIDs,
                amalgamationSubjectIDs: subject.amalgamationSubjectIDs,
                visuallySimilarSubjectIDs: subject.visuallySimilarSubjectIDs, partsOfSpeech: subject.partsOfSpeech
            )
        }.sorted { $0.id < $1.id }
        return (subjects, currentKanjiIndices)
    }

    func validate(receipt: OfflineReferenceReceipt) throws {
        guard version == 1 else { throw OfflineReferenceError.unsupportedVersion }
        guard generationID == receipt.generationID, credentialScope == receipt.credentialScope,
            evidence == receipt.evidence, subjects.count == receipt.downloadedSubjectCount,
            Set(subjects.map(\.id)).count == subjects.count,
            subjects.allSatisfy({ subject in
                subject.id > 0 && (1...evidence.access.maximumLevel).contains(subject.level)
                    && SubjectType(rawValue: subject.object) != nil && subject.catalogState == nil
                    && subject.characterImages.isEmpty && subject.pronunciationAudios.isEmpty
                    && subject.documentURL == nil
                    && subject.acceptedMeanings.contains(where: { !$0.isEmpty })
            })
        else { throw OfflineReferenceError.corrupt }
    }
}
