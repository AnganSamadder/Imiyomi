import Foundation

public protocol UsagePatternRepositoryProtocol: Sendable {
    func fetchUsagePatterns(for subject: SubjectSnapshot) async throws -> [UsagePattern]
}

