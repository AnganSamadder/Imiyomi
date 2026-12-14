import Foundation

/// Confirmation is an invalidation signal, not a reset-processing completion receipt.
public struct AccountReset: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let id: Int
    public let object: String
    public let data: Details

    public struct Details: Codable, Equatable, Hashable, Sendable {
        public let createdAt: Date
        public let originalLevel: Int
        public let targetLevel: Int
        public let confirmedAt: Date?

    }
}

public enum AccountResetReadError: Error, Equatable {
    case invalidResponse
}

extension AccountReset.Details {
    enum CodingKeys: String, CodingKey {
        case createdAt = "created_at"
        case originalLevel = "original_level"
        case targetLevel = "target_level"
        case confirmedAt = "confirmed_at"
    }
}
