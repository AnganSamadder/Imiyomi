public struct EmptyUsagePatternRepository: UsagePatternRepositoryProtocol {
    public init() {}

    public func fetchUsagePatterns(for _: SubjectSnapshot) async throws -> [UsagePattern] {
        []
    }
}
