import Foundation
import WaniKaniCore

protocol OfflineReferenceReading: Sendable {
    var receipt: OfflineReferenceReceipt { get }
    func validateAccess(at now: Date) async throws
    func search(query: String, locale: Locale, at now: Date) async throws -> SubjectSearchResults
    func searchPage(query: String, filter: SubjectSearchFilter, locale: Locale,
                    after cursor: SubjectSearchCursor?, at now: Date) async throws -> SubjectSearchResults
    func subject(id: Int, at now: Date) async throws -> SubjectSnapshot?
    func subjects(ids: [Int], at now: Date) async throws -> [SubjectSnapshot]
}

extension OfflineReferenceReading {
    func searchPage(query: String, filter: SubjectSearchFilter, locale: Locale,
                    after cursor: SubjectSearchCursor?, at now: Date) async throws -> SubjectSearchResults {
        guard cursor == nil else { throw SubjectSearchPageError.continuationUnavailable }
        guard filter == .all else { throw SubjectSearchFilterError.incompleteCatalog }
        let result = try await search(query: query, locale: locale, at: now)
        return SubjectSearchResults(subjects: result.subjects, totalCount: result.totalCount)
    }
}

extension OfflineReferenceReader: OfflineReferenceReading {}

struct OfflineReferenceQueryOwner: Codable, Equatable {
    let query: String
    let submittedQuery: String
}

struct OfflineReferenceBrowserRecovery: Codable, Equatable {
    var version = 1
    let query: String
    let submittedQuery: String
    let selectedSubjectID: Int?
    var onlineQueryAtSave: OfflineReferenceQueryOwner?
}

@MainActor
struct OfflineReferenceBrowserAccess {
    let open: () async throws -> any OfflineReferenceReading
    let validate: (OfflineReferenceReceipt?) throws -> Void
    var loadRecovery: (String?) -> OfflineReferenceBrowserRecovery? = { _ in nil }
    var saveRecovery: (OfflineReferenceBrowserRecovery) -> Void = { _ in }

    static let unavailable = Self(
        open: { throw OfflineReferenceError.unavailable },
        validate: { _ in throw OfflineReferenceError.unavailable }
    )
}

enum OfflineReferenceBrowserFailure: Equatable, Sendable {
    case notDownloaded, unreadable, unsupported, expired, clockChanged, pendingWork, verificationRequired, retired

    init(_ error: Error) {
        switch error {
        case OfflineReferenceError.unavailable: self = .notDownloaded
        case OfflineReferenceError.expired: self = .expired
        case OfflineReferenceError.pendingMutations: self = .pendingWork
        case OfflineReferenceError.corrupt, OfflineReferenceError.invalidSubjects: self = .unreadable
        case OfflineReferenceError.unsupportedVersion: self = .unsupported
        case OfflineReferenceError.clockChanged: self = .clockChanged
        case OfflineReferenceError.accountChanged, AccountRuntime.OwnershipError.retired: self = .retired
        default: self = .verificationRequired
        }
    }

    var message: String {
        switch self {
        case .notDownloaded:
            "Definitions have not been downloaded for this account. Reconnect and Retry Sync to prepare them."
        case .unreadable:
            "The saved definitions could not be read safely. Retry Sync when connected."
        case .unsupported:
            "This download needs a newer app version. Update the app before opening it."
        case .clockChanged:
            "The device clock is earlier than this download. Check its date and time before retrying."
        case .expired:
            "Saved account access has expired. Reconnect and Retry Sync to verify access."
        case .pendingWork:
            "Pending study or Community work needs reconciliation. Reconnect and Retry Sync before opening definitions."
        case .verificationRequired:
            "Account access needs verification before these definitions can open. Reconnect and Retry Sync."
        case .retired:
            "This saved reference belongs to an account session that has ended."
        }
    }
}

struct OfflineReferenceSearchRepository: SearchRepositoryProtocol {
    let reader: any OfflineReferenceReading
    let check: @MainActor @Sendable () throws -> Void
    let failed: @MainActor @Sendable (Error) -> Void
    let now: @Sendable () -> Date

    func searchSubjects(query: String) async throws -> [SubjectSnapshot] {
        try await searchSubjectResults(query: query).subjects
    }

    func searchSubjectResults(query: String) async throws -> SubjectSearchResults {
        do {
            try await check()
            let result = try await reader.search(query: query, locale: .current, at: now())
            try await check()
            return result
        } catch {
            if !(error is CancellationError) { await failed(error) }
            throw error
        }
    }

    func searchSubjectPage(query: String, filter: SubjectSearchFilter, locale: Locale,
                           after cursor: SubjectSearchCursor?) async throws -> SubjectSearchResults {
        do {
            try Task.checkCancellation()
            try await check()
            let result = try await reader.searchPage(query: query, filter: filter, locale: locale,
                after: cursor, at: now())
            try Task.checkCancellation()
            try await check()
            return result
        } catch {
            if !(error is CancellationError), !(error is SubjectSearchPageError) { await failed(error) }
            throw error
        }
    }

}
