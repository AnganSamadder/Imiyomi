import Foundation
@testable import WaniKaniCore

enum SubjectSearchTestData {
    static func snapshot(_ id: Int = 1, object: String = "kanji", slug: String = "room",
                         level: Int = 1, position: Int? = nil) -> SubjectSnapshot {
        SubjectSnapshot(id: id, object: object, characters: "部屋", slug: slug, level: level,
                        lessonPosition: position,
                        meanings: [.init(meaning: "Room", primary: true, acceptedAnswer: false)],
                        readings: [.init(reading: "へや", primary: true, acceptedAnswer: true)])
    }

    static func subject(_ id: Int = 1, object: String = "kanji") -> [String: Any] {
        let data: [String: Any] = [
            "created_at": "2024-01-01T00:00:00Z", "level": 3, "slug": "room",
            "characters": object == "radical" ? NSNull() : "部屋" as Any,
            "document_url": "https://www.wanikani.com/kanji/room", "lesson_position": 8,
            "meanings": [["meaning": "Room", "primary": true, "accepted_answer": false],
                         ["meaning": "Chamber", "primary": false, "accepted_answer": true]],
            "readings": object == "kana_vocabulary" ? [] : [
                ["reading": "へや", "primary": true, "accepted_answer": false, "type": "kunyomi"],
                ["reading": "べや", "primary": false, "accepted_answer": true, "type": "onyomi"]],
            "auxiliary_meanings": [["meaning": "Space", "type": "blacklist"]],
            "meaning_mnemonic": "meaning mnemonic", "meaning_hint": "meaning hint",
            "reading_mnemonic": "reading mnemonic", "reading_hint": "reading hint",
            "character_images": [["url": "https://assets.invalid/room.png", "content_type": "image/png",
                                  "metadata": ["inline_styles": false]]],
            "context_sentences": [["en": "This is a room.", "ja": "部屋です。"]],
            "pronunciation_audios": [["url": "https://assets.invalid/room.mp3", "content_type": "audio/mpeg",
                "metadata": ["gender": "female", "source_id": 2, "pronunciation": "へや",
                             "voice_actor_id": 4, "voice_actor_name": "Synthetic", "voice_description": "Test voice"]]],
            "component_subject_ids": [10, 11], "amalgamation_subject_ids": [20, 21],
            "visually_similar_subject_ids": [30], "parts_of_speech": ["noun"],
            "spaced_repetition_system_id": 1
        ]
        return ["id": id, "object": object, "url": "https://api.wanikani.com/v2/subjects/\(id)",
                "data_updated_at": "2024-01-01T00:00:00Z", "data": data]
    }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
    static func decoded(_ id: Int = 1, object: String = "kanji") throws -> SubjectData {
        try decoder().decode(SubjectData.self, from: JSONSerialization.data(withJSONObject: subject(id, object: object)))
    }
    static func page(_ ids: [Int], next: String? = nil) throws -> Data {
        try JSONSerialization.data(withJSONObject: [
            "object": "collection", "url": "https://api.wanikani.com/v2/subjects", "total_count": ids.count,
            "pages": ["per_page": 1000, "next_url": next as Any? ?? NSNull(), "previous_url": NSNull()],
            "data": ids.map { subject($0) }
        ])
    }
}
