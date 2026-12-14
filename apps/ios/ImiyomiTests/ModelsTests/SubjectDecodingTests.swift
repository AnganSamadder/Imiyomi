import Foundation
import Testing
@testable import WaniKaniCore

struct SubjectDecodingTests {
    @Test(arguments: ["radical", "kanji", "vocabulary", "kana_vocabulary"])
    func decodesEverySubjectKind(_ kind: String) throws {
        let subject = try SubjectReadFixtures.decoder().decode(
            SubjectData.self, from: SubjectReadFixtures.resource(kind: kind)
        )
        #expect(subject.id == 42)
        #expect(subject.object == kind)
        #expect(subject.dataUpdatedAt?.timeIntervalSince1970 == 1704067200)
        switch subject.data {
        case .radical(let data):
            #expect(kind == "radical")
            #expect(data.characters == nil)
            #expect(data.characterImages.first?.metadata?.inlineStyles == true)
            #expect(data.meanings.first?.acceptedAnswer == true)
        case .kanji(let data):
            #expect(kind == "kanji")
            #expect(data.readings.first?.reading == "か")
            #expect(data.componentSubjectIDs == [1])
            #expect(data.visuallySimilarSubjectIDs == [2])
        case .vocabulary(let data):
            #expect(["vocabulary", "kana_vocabulary"].contains(kind))
            #expect(data.contextSentences.first?.ja == "かな。")
            #expect(data.pronunciationAudios.first?.metadata?.voiceActorID == 7)
            #expect(data.auxiliaryMeanings.first?.type == "blacklist")
        }
    }

    @Test func preservesDefaultsForSparseKanaVocabulary() throws {
        let resource = try SubjectReadFixtures.resource(kind: "kana_vocabulary", sparse: true)
        let subject = try SubjectReadFixtures.decoder().decode(SubjectData.self, from: resource)
        guard case .vocabulary(let data) = subject.data else {
            Issue.record("Expected shared vocabulary payload for kana_vocabulary")
            return
        }
        #expect(data.readings.isEmpty)
        #expect(data.contextSentences.isEmpty)
        #expect(data.pronunciationAudios.isEmpty)
        #expect(data.meaningMnemonic == "")
        #expect(data.readingMnemonic == "")
    }

    @Test(arguments: ["unknown_object", "missing_level", "invalid_created_at"])
    func rejectsInvalidTypedPayloads(_ mutation: String) throws {
        var resource = SubjectReadFixtures.dictionary(kind: "kanji")
        var data = try #require(resource["data"] as? [String: Any])
        switch mutation {
        case "unknown_object": resource["object"] = "assignment"
        case "missing_level": data.removeValue(forKey: "level")
        default: data["created_at"] = "not-a-date"
        }
        resource["data"] = data
        let encoded = try JSONSerialization.data(withJSONObject: resource)
        #expect(throws: DecodingError.self) {
            try SubjectReadFixtures.decoder().decode(SubjectData.self, from: encoded)
        }
    }

    @Test func decodesEmptyCollectionAndPagination() throws {
        let encoded = try SubjectReadFixtures.page(ids: [], next: nil)
        let page = try SubjectReadFixtures.decoder().decode(CollectionEnvelope<SubjectData>.self, from: encoded)
        #expect(page.data.isEmpty)
        #expect(page.totalCount == 0)
        #expect(page.pages.perPage == 1)
        #expect(page.pages.nextURL == nil)
        #expect(page.pages.previousURL == nil)
    }
}

enum SubjectReadFixtures {
    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    static func dictionary(kind: String, id: Int = 42, sparse: Bool = false) -> [String: Any] {
        var data: [String: Any] = [
            "created_at": "2024-01-01T00:00:00Z", "level": 1, "slug": "synthetic",
            "document_url": "https://www.wanikani.com/subjects/synthetic",
            "lesson_position": 1, "spaced_repetition_system_id": 1
        ]
        if kind != "radical" { data["characters"] = "かな" }
        if sparse == false {
            data.merge([
                "meanings": [["meaning": "Synthetic", "primary": true, "accepted_answer": true]],
                "auxiliary_meanings": [["meaning": "Other", "type": "blacklist"]],
                "readings": [["reading": "か", "primary": true, "accepted_answer": true, "type": "onyomi"]],
                "character_images": [["url": "https://example.invalid/radical.svg", "content_type": "image/svg+xml",
                                      "metadata": ["inline_styles": true]]],
                "component_subject_ids": [1], "visually_similar_subject_ids": [2],
                "context_sentences": [["en": "Synthetic.", "ja": "かな。"]],
                "pronunciation_audios": [["url": "https://example.invalid/audio.mp3", "content_type": "audio/mpeg",
                                          "metadata": ["voice_actor_id": 7]]]
            ]) { _, value in value }
        }
        return ["id": id, "object": kind, "url": "https://api.wanikani.com/v2/subjects/\(id)",
                "data_updated_at": "2024-01-01T00:00:00Z", "data": data]
    }

    static func resource(kind: String, id: Int = 42, sparse: Bool = false) throws -> Data {
        try JSONSerialization.data(withJSONObject: dictionary(kind: kind, id: id, sparse: sparse))
    }

    static func page(ids: [Int], next: String?, total: Int? = nil) throws -> Data {
        try JSONSerialization.data(withJSONObject: [
            "object": "collection", "url": "https://api.wanikani.com/v2/subjects",
            "pages": ["per_page": 1, "next_url": next as Any? ?? NSNull(), "previous_url": NSNull()],
            "total_count": total ?? ids.count, "data_updated_at": "2024-01-01T00:00:00Z",
            "data": ids.map { dictionary(kind: "kanji", id: $0) }
        ])
    }
}
