import Foundation

// MARK: - Single Resource Envelope

public struct ResourceEnvelope<T: Decodable>: Decodable {
    public let object: String
    public let url: String
    public let dataUpdatedAt: Date?
    public let data: T

    private enum CodingKeys: String, CodingKey {
        case object, url
        case dataUpdatedAt = "data_updated_at"
        case data
    }
}
