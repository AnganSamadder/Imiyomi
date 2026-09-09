import Foundation

public struct SubjectData: Decodable, Identifiable {
    public let id: Int
    public let object: String
    public let url: String
    public let dataUpdatedAt: Date?
    public let data: SubjectContent

    private enum CodingKeys: String, CodingKey {
        case id, object, url, data
        case dataUpdatedAt = "data_updated_at"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        object = try container.decode(String.self, forKey: .object)
        url = try container.decode(String.self, forKey: .url)
        dataUpdatedAt = try container.decodeIfPresent(Date.self, forKey: .dataUpdatedAt)

        switch object {
        case "radical":
            data = .radical(try container.decode(RadicalData.self, forKey: .data))
        case "kanji":
            data = .kanji(try container.decode(KanjiData.self, forKey: .data))
        case "vocabulary", "kana_vocabulary":
            data = .vocabulary(try container.decode(VocabularyData.self, forKey: .data))
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .object,
                in: container,
                debugDescription: "Unknown subject type: \(object)"
            )
        }
    }

    public init(id: Int, object: String, url: String, dataUpdatedAt: Date?, data: SubjectContent) {
        self.id = id
        self.object = object
        self.url = url
        self.dataUpdatedAt = dataUpdatedAt
        self.data = data
    }
}

public enum SubjectContent: Equatable {
    case radical(RadicalData)
    case kanji(KanjiData)
    case vocabulary(VocabularyData)
}
