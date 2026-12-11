import Foundation
import WaniKaniCore

public final class MockUsagePatternRepository: UsagePatternRepositoryProtocol, @unchecked Sendable {
    public var patternsBySubjectID: [Int: [UsagePattern]] = [:]
    public var error: Error?
    public var fetchedSubjectIDs: [Int] = []

    public init() {}

    public func fetchUsagePatterns(for subject: SubjectSnapshot) async throws -> [UsagePattern] {
        if let error { throw error }
        fetchedSubjectIDs.append(subject.id)
        return patternsBySubjectID[subject.id] ?? []
    }
}
