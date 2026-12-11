import Foundation
import Testing
@testable import WaniKaniCore

struct SubjectSearchMatcherTests {
    private let locale = Locale(identifier: "en_US")

    @Test(arguments: ["radical", "kanji", "vocabulary", "kana_vocabulary"])
    func directConversionRetainsDecodedDefaults(_ object: String) throws {
        var payload = SubjectSearchTestData.subject(object: object)
        var data = try #require(payload["data"] as? [String: Any])
        for key in ["meanings", "readings", "auxiliary_meanings", "character_images", "context_sentences",
                    "pronunciation_audios", "component_subject_ids", "amalgamation_subject_ids",
                    "visually_similar_subject_ids", "parts_of_speech", "meaning_hint", "reading_hint"] {
            data.removeValue(forKey: key)
        }
        payload["data"] = data
        let decoded = try SubjectSearchTestData.decoder().decode(SubjectData.self,
            from: JSONSerialization.data(withJSONObject: payload))
        let snapshot = SubjectSnapshot(subject: decoded)
        #expect(snapshot.meanings.isEmpty && snapshot.readings.isEmpty && snapshot.auxiliaryMeanings.isEmpty)
        #expect(snapshot.characterImages.isEmpty && snapshot.contextSentences.isEmpty && snapshot.pronunciationAudios.isEmpty)
        #expect(snapshot.componentSubjectIDs.isEmpty && snapshot.amalgamationSubjectIDs.isEmpty)
        #expect(snapshot.visuallySimilarSubjectIDs.isEmpty && snapshot.partsOfSpeech.isEmpty)
        #expect(snapshot.meaningHint == nil && snapshot.readingHint == nil && snapshot.catalogState == nil)
    }

    @Test(arguments: ["radical", "kanji", "vocabulary", "kana_vocabulary"])
    func directConversionPreservesEverySupportedField(_ object: String) throws {
        let subject = try SubjectSearchTestData.decoded(42, object: object)
        let snapshot = SubjectSnapshot(subject: subject)
        #expect(snapshot.id == 42 && snapshot.object == object)
        #expect(snapshot.level == 3 && snapshot.lessonPosition == 8 && snapshot.slug == "room")
        #expect(snapshot.documentURL == "https://www.wanikani.com/kanji/room")
        #expect(snapshot.primaryMeaning == "Room" && snapshot.acceptedMeanings == ["Chamber"])
        #expect(snapshot.auxiliaryMeanings == [.init(meaning: "Space", type: "blacklist")])
        #expect(snapshot.meaningMnemonic == "meaning mnemonic")
        #expect(snapshot.catalogState == nil)
        switch subject.data {
        case .radical(let data):
            #expect(snapshot.characters == nil && snapshot.characterImages == data.characterImages)
            #expect(snapshot.amalgamationSubjectIDs == [20, 21])
            #expect(snapshot.readings.isEmpty && snapshot.readingMnemonic == nil)
            #expect(snapshot.meaningHint == nil && snapshot.readingHint == nil)
            #expect(snapshot.componentSubjectIDs.isEmpty && snapshot.visuallySimilarSubjectIDs.isEmpty)
            #expect(snapshot.contextSentences.isEmpty && snapshot.pronunciationAudios.isEmpty && snapshot.partsOfSpeech.isEmpty)
        case .kanji(let data):
            #expect(snapshot.characters == "部屋" && snapshot.characterImages.isEmpty)
            #expect(snapshot.primaryReading == "へや" && snapshot.acceptedReadings == ["べや"])
            #expect(snapshot.readings.map(\.type) == data.readings.map(\.type))
            #expect(snapshot.meaningHint == "meaning hint" && snapshot.readingHint == "reading hint")
            #expect(snapshot.readingMnemonic == "reading mnemonic")
            #expect(snapshot.componentSubjectIDs == [10, 11] && snapshot.amalgamationSubjectIDs == [20, 21])
            #expect(snapshot.visuallySimilarSubjectIDs == [30])
            #expect(snapshot.contextSentences.isEmpty && snapshot.pronunciationAudios.isEmpty && snapshot.partsOfSpeech.isEmpty)
        case .vocabulary(let data):
            #expect(snapshot.characters == "部屋" && snapshot.characterImages.isEmpty)
            #expect(snapshot.readings.map(\.reading) == data.readings.map(\.reading))
            #expect(snapshot.readings.map(\.primary) == data.readings.map(\.primary))
            #expect(snapshot.readings.map(\.acceptedAnswer) == data.readings.map(\.acceptedAnswer))
            #expect(snapshot.readings.map(\.type) == data.readings.map(\.type))
            #expect(snapshot.readingMnemonic == "reading mnemonic")
            #expect(snapshot.meaningHint == nil && snapshot.readingHint == nil)
            #expect(snapshot.contextSentences == data.contextSentences)
            #expect(snapshot.pronunciationAudios == data.pronunciationAudios)
            #expect(snapshot.componentSubjectIDs == [10, 11] && snapshot.partsOfSpeech == ["noun"])
            #expect(snapshot.amalgamationSubjectIDs.isEmpty && snapshot.visuallySimilarSubjectIDs.isEmpty)
        }
    }

    @Test(arguments: ["部屋", "slug-only", "ＭÉＡＮＩＮＧ", "aux-only", "へや", "noun"])
    func searchesAllFieldsWithSourceFolding(_ query: String) throws {
        let subject = SubjectSnapshot(id: 1, object: "kanji", characters: "部屋", slug: "slug-only", level: 1,
            meanings: [.init(meaning: "meaning", primary: false, acceptedAnswer: false)],
            readings: [.init(reading: "へや", primary: false, acceptedAnswer: false)],
            auxiliaryMeanings: [.init(meaning: "aux-only", type: "blacklist")], partsOfSpeech: ["noun"])
        let results = try SubjectSearchMatcher.results(in: [subject], query: " \(query)\n", locale: locale)
        #expect(results.subjects.map(\.id) == [1])
    }

    @Test func rankingPrecedesTypeAndTieBreaksRemainStable() throws {
        func item(_ id: Int, _ slug: String, _ object: String = "kanji", _ level: Int = 1,
                  _ position: Int? = nil) -> SubjectSnapshot {
            SubjectSnapshot(id: id, object: object, characters: nil, slug: slug, level: level,
                            lessonPosition: position, meanings: [], readings: [])
        }
        let corpus = [item(9, "x-room", "radical"), item(8, "roomy", "radical"),
                      item(7, "room", "kana_vocabulary"), item(6, "room", "vocabulary"),
                      item(5, "room", "kanji", 2), item(4, "room", "kanji", 1, 3),
                      item(3, "room", "kanji", 1, 2), item(2, "room", "kanji", 1, 2),
                      item(1, "room", "radical")]
        #expect(try SubjectSearchMatcher.results(in: corpus, query: "room", locale: locale).subjects.map(\.id)
                == [1, 2, 3, 4, 5, 6, 7, 8, 9])
        // Missing positions follow known positions; ties still use localized slugs.
        let fallback = [item(11, "room-z", "kanji", 1, 1), item(10, "room-a")]
        #expect(try SubjectSearchMatcher.results(in: fallback, query: "room", locale: locale).subjects.map(\.id) == [11, 10])
        let missing = [item(13, "room-z"), item(12, "room-a")]
        #expect(try SubjectSearchMatcher.results(in: missing, query: "room", locale: locale).subjects.map(\.id) == [12, 13])
    }

    @Test func mixedOptionalPositionsHaveTransitiveOrderForEveryPermutation() throws {
        let values = [SubjectSearchTestData.snapshot(1, slug: "z", position: 1),
                      SubjectSearchTestData.snapshot(2, slug: "m"),
                      SubjectSearchTestData.snapshot(3, slug: "a", position: 2)]
        func before(_ left: SubjectSnapshot, _ right: SubjectSnapshot) throws -> Bool {
            try SubjectSearchMatcher.results(in: [left, right], query: "room", locale: locale).subjects.first?.id == left.id
        }
        for a in values {
            for b in values where b.id != a.id {
                for c in values where c.id != a.id && c.id != b.id {
                    let sorted = try SubjectSearchMatcher.results(in: [a, b, c], query: "room", locale: locale)
                    #expect(sorted.subjects.map(\.id) == [1, 3, 2])
                    if try before(a, b) && before(b, c) { #expect(try before(a, c)) }
                }
            }
        }
    }

    @Test func countsAllMatchesBeforeCappingAndSeparatesEmptyQueries() throws {
        let corpus = (1...501).map { SubjectSearchTestData.snapshot($0) }
        let result = try SubjectSearchMatcher.results(in: corpus, query: "room", locale: locale)
        #expect(result.totalCount == 501 && result.subjects.count == 500 && result.isTruncated)
        #expect(result.subjects.map(\.id) == Array(1...500))
        #expect(try SubjectSearchMatcher.results(in: corpus, query: "\n ").totalCount == 0)
        #expect(try SubjectSearchMatcher.results(in: corpus, query: "absent").subjects.isEmpty)
    }

    @Test func cancelledMatchingDoesNotReturnResults() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try SubjectSearchMatcher.results(in: [SubjectSearchTestData.snapshot()], query: "room")
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @Test func typeAndLevelComposeBeforeThePresentationLimitAndPreserveRanking() throws {
        let earlier = (1...501).map { SubjectSearchTestData.snapshot($0, object: "radical", level: 1) }
        let desired = [SubjectSearchTestData.snapshot(504, object: "vocabulary", slug: "roomy", level: 3),
                       SubjectSearchTestData.snapshot(503, object: "vocabulary", slug: "room", level: 3),
                       SubjectSearchTestData.snapshot(502, object: "vocabulary", level: 2)]
        let result = try SubjectSearchMatcher.results(in: earlier + desired, query: "room", locale: locale,
            filter: SubjectSearchFilter(type: .vocabulary, level: 3))
        #expect(result.subjects.map(\.id) == [503, 504])
        #expect(result.totalCount == 2 && !result.isTruncated)
        let level = try SubjectSearchMatcher.results(in: earlier + desired, query: "room", locale: locale,
            filter: SubjectSearchFilter(level: 2))
        #expect(level.subjects.map(\.id) == [502])
    }

    @Test func invalidFilterCannotBecomeAnUnfilteredSearch() async {
        #expect(throws: SubjectSearchFilterError.invalidLevel) {
            try SubjectSearchMatcher.results(in: [SubjectSearchTestData.snapshot()], query: "room",
                filter: SubjectSearchFilter(level: 0))
        }
    }

    @Test func truncatedLegacyRepositoryCannotSilentlyFilterOnlyItsPrefix() async throws {
        let prefix = (1...500).map { SubjectSearchTestData.snapshot($0, object: "radical") }
        let repository = PrefixOnlySearchRepository(results: .init(subjects: prefix, totalCount: 501))
        let unchanged = try await repository.searchSubjectResults(query: "room", filter: .all)
        #expect(unchanged.totalCount == 501 && unchanged.subjects.count == 500)
        await #expect(throws: SubjectSearchFilterError.incompleteCatalog) {
            try await repository.searchSubjectResults(query: "room", filter: SubjectSearchFilter(type: .vocabulary))
        }
    }
}

private struct PrefixOnlySearchRepository: SearchRepositoryProtocol {
    let results: SubjectSearchResults
    func searchSubjects(query: String) async throws -> [SubjectSnapshot] { results.subjects }
    func searchSubjectResults(query: String) async throws -> SubjectSearchResults { results }
}
