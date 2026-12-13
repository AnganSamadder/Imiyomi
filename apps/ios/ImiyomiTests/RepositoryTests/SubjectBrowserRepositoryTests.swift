import XCTest
@testable import WaniKaniCore

@MainActor
final class SubjectBrowserRepositoryTests: XCTestCase {
    private var persistenceManager: PersistenceManager!
    private var sut: SubjectBrowserRepository!
    private var defaultsSuiteName: String!
    private var userDefaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaultsSuiteName = "SubjectBrowserRepositoryTests.\(UUID().uuidString)"
        userDefaults = UserDefaults(suiteName: defaultsSuiteName)!
        persistenceManager = PersistenceManager(inMemory: true)
        sut = SubjectBrowserRepository(
            persistenceManager: persistenceManager,
            api: WaniKaniAPI(networkClient: RepositoryReadMockClient(), apiToken: "fixture-token"),
            preferencesManager: PreferencesManager(userDefaults: userDefaults),
            isCurrentAccount: { true }
        )
        persistenceManager.saveSubjects([
            makeRadical(id: 1, level: 1, characters: "一", slug: "ground", meaning: "Ground"),
            makeRadical(id: 2, level: 2, characters: "言", slug: "speech", meaning: "Speech"),
            makeVocabularyRoom()
        ])
    }

    override func tearDown() {
        sut = nil
        persistenceManager = nil
        userDefaults.removePersistentDomain(forName: defaultsSuiteName)
        userDefaults = nil
        defaultsSuiteName = nil
        super.tearDown()
    }

    func test_searchSubjectResults_knownLessonPositionPrecedesMissingPosition() async throws {
        persistenceManager.saveSubjects([
            makeRadical(id: 10, level: 1, characters: "共", slug: "z-positioned", meaning: "Position Order"),
            makeRadical(id: 11, level: 1, characters: "同", slug: "a-unpositioned", meaning: "Position Order")
        ])
        let positioned = try XCTUnwrap(persistenceManager.fetchSubject(id: 10))
        positioned.lessonPosition = 1
        let unpositioned = try XCTUnwrap(persistenceManager.fetchSubject(id: 11))
        unpositioned.lessonPosition = nil
        try persistenceManager.save()

        let result = try await sut.searchSubjectResults(query: "Position Order")

        XCTAssertEqual(result.subjects.map(\.id), [10, 11])
    }

    func test_fetchSubjects_filtersCachedCatalogByLevel() async throws {
        let subjects = try await sut.fetchSubjects(level: 1)

        XCTAssertEqual(subjects.map(\.id), [1, 3])
    }

    func test_searchSubjects_matchesMeaningReadingAndCharacters() async throws {
        let meaningMatches = try await sut.searchSubjects(query: "room")
        let readingMatches = try await sut.searchSubjects(query: "へや")
        let characterMatches = try await sut.searchSubjects(query: "部屋")

        XCTAssertEqual(meaningMatches.map(\.id), [3])
        XCTAssertEqual(readingMatches.map(\.id), [3])
        XCTAssertEqual(characterMatches.map(\.id), [3])
    }

    func test_searchSubjects_matchesAuxiliaryMeaning() async throws {
        let auxiliaryMeaningMatches = try await sut.searchSubjects(query: "chamber")

        XCTAssertEqual(auxiliaryMeaningMatches.map(\.id), [3])
    }

    func test_searchSubjects_matchesSlugAndPartOfSpeechAsNativeExtensions() async throws {
        let slugMatches = try await sut.searchSubjects(query: "部屋")
        let partOfSpeechMatches = try await sut.searchSubjects(query: "noun")

        XCTAssertEqual(slugMatches.map(\.id), [3])
        XCTAssertEqual(partOfSpeechMatches.map(\.id), [3])
    }

    func test_searchSubjectResults_exactAlternateReadingTie_ordersOfficialSubjectFamilies() async throws {
        try persistenceManager.saveUserOrThrow(.mock())
        persistenceManager.saveSubjects([makeKanjiOfficialWithAlternateHeyaReading()])

        let result = try await sut.searchSubjectResults(query: "へや")

        XCTAssertEqual(result.totalCount, 2)
        XCTAssertEqual(result.subjects.map(\.id), [4, 3])
        XCTAssertEqual(result.subjects.map(\.primaryMeaning), ["Official", "Room"])
        XCTAssertEqual(result.subjects.map(\.primaryReading), ["そう", "へや"])
    }

    func test_searchSubjectResults_differentMatchStrengths_rankBeforeSubjectFamily() async throws {
        persistenceManager.saveSubjects([
            makeRadical(
                id: 10,
                level: 1,
                characters: "中",
                slug: "inside-room-reference",
                meaning: "Before Room After"
            ),
            makeMatchingKanji(
                id: 11,
                slug: "room-official",
                meaning: "Room Official"
            )
        ])

        let result = try await sut.searchSubjectResults(query: "room")

        XCTAssertEqual(result.subjects.map(\.id), [3, 11, 10])
        XCTAssertEqual(result.subjects.map(\.object), ["vocabulary", "kanji", "radical"])
        XCTAssertEqual(result.subjects.map(\.primaryMeaning), ["Room", "Room Official", "Before Room After"])
    }

    func test_searchSubjectResults_equalStrength_normalizesQueryAndOrdersEverySubjectFamily() async throws {
        persistenceManager.saveSubjects([
            makeRadical(
                id: 20,
                level: 1,
                characters: "共",
                slug: "shared-match-radical",
                meaning: "Shared Match"
            ),
            makeMatchingKanji(
                id: 21,
                slug: "shared-match-kanji",
                meaning: "Shared Match"
            ),
            makeMatchingVocabulary(
                id: 22,
                object: "vocabulary",
                slug: "shared-match-vocabulary",
                characters: "共有",
                meaning: "Shared Match"
            ),
            makeMatchingVocabulary(
                id: 23,
                object: "kana_vocabulary",
                slug: "shared-match-kana-vocabulary",
                characters: "きょうゆう",
                meaning: "Shared Match"
            )
        ])

        let result = try await sut.searchSubjectResults(query: "  SHARED MATCH  ")

        XCTAssertEqual(result.totalCount, 4)
        XCTAssertEqual(result.subjects.map(\.id), [20, 21, 22, 23])
        XCTAssertEqual(
            result.subjects.map(\.object),
            ["radical", "kanji", "vocabulary", "kana_vocabulary"]
        )
    }

    func test_searchSubjectResults_moreThanOfficialLimit_reportsFullTotalAndFirstFiveHundred() async throws {
        persistenceManager.saveSubjects(makeMatchingRadicals(count: 501))

        let result = try await sut.searchSubjectResults(query: "volume-match")

        XCTAssertEqual(result.totalCount, 501)
        XCTAssertEqual(result.subjects.count, 500)
        XCTAssertEqual(result.subjects.first?.id, 10_000)
        XCTAssertEqual(result.subjects.last?.id, 10_499)
        XCTAssertFalse(result.subjects.contains { $0.id == 10_500 })
        XCTAssertTrue(result.isTruncated)
    }

    func test_searchSubjectResults_exactlyOfficialLimit_isNotTruncated() async throws {
        persistenceManager.saveSubjects(makeMatchingRadicals(count: 500))

        let result = try await sut.searchSubjectResults(query: "volume-match")

        XCTAssertEqual(result.totalCount, 500)
        XCTAssertEqual(result.subjects.count, 500)
        XCTAssertFalse(result.isTruncated)
    }

    func test_subjectCatalogState_classifiesAssignmentLifecycle() {
        let inLessons = makeAssignmentSnapshot(subjectID: 1, srsStage: 0, startedAt: nil)
        let inReviews = makeAssignmentSnapshot(
            subjectID: 2,
            srsStage: 4,
            startedAt: Date(timeIntervalSince1970: 200)
        )
        let burned = makeAssignmentSnapshot(
            subjectID: 3,
            srsStage: 9,
            startedAt: Date(timeIntervalSince1970: 200),
            burnedAt: Date(timeIntervalSince1970: 300)
        )

        XCTAssertEqual(SubjectCatalogState(assignment: nil), .locked)
        XCTAssertEqual(SubjectCatalogState(assignment: inLessons), .inLessons)
        XCTAssertEqual(SubjectCatalogState(assignment: inReviews), .inReviews)
        XCTAssertEqual(SubjectCatalogState(assignment: burned), .burned)
    }

    func test_fetchSubjects_enrichesSubjectsWithAssignmentState() async throws {
        persistenceManager.saveAssignments([
            makeAssignment(subjectID: 1, srsStage: 0, startedAt: nil),
            makeAssignment(
                subjectID: 3,
                subjectType: .vocabulary,
                srsStage: 9,
                startedAt: Date(timeIntervalSince1970: 200),
                burnedAt: Date(timeIntervalSince1970: 300)
            )
        ])

        let subjects = try await sut.fetchSubjects(level: 1)

        XCTAssertEqual(subjects.first(where: { $0.id == 1 })?.catalogState, .inLessons)
        XCTAssertEqual(subjects.first(where: { $0.id == 3 })?.catalogState, .burned)
    }

    private func makeRadical(
        id: Int,
        level: Int,
        characters: String,
        slug: String,
        meaning: String,
        lessonPosition: Int = 0
    ) -> SubjectData {
        SubjectData(
            id: id,
            object: "radical",
            url: "https://api.wanikani.com/v2/subjects/\(id)",
            dataUpdatedAt: nil,
            data: .radical(
                RadicalData(
                    createdAt: Date(timeIntervalSince1970: 1_700_000_000),
                    level: level,
                    slug: slug,
                    documentURL: "https://www.wanikani.com/radicals/\(slug)",
                    characters: characters,
                    characterImages: [],
                    meanings: [Meaning(meaning: meaning, primary: true, acceptedAnswer: true)],
                    auxiliaryMeanings: [],
                    amalgamationSubjectIDs: [],
                    meaningMnemonic: "Remember \(meaning).",
                    lessonPosition: lessonPosition,
                    spacedRepetitionSystemID: 1
                )
            )
        )
    }

    private func makeVocabularyRoom() -> SubjectData {
        SubjectData(
            id: 3,
            object: "vocabulary",
            url: "https://api.wanikani.com/v2/subjects/3",
            dataUpdatedAt: nil,
            data: .vocabulary(
                VocabularyData(
                    createdAt: Date(timeIntervalSince1970: 1_700_000_000),
                    level: 1,
                    slug: "部屋",
                    documentURL: "https://www.wanikani.com/vocabulary/部屋",
                    characters: "部屋",
                    meanings: [Meaning(meaning: "Room", primary: true, acceptedAnswer: true)],
                    auxiliaryMeanings: [AuxiliaryMeaning(meaning: "Chamber", type: "whitelist")],
                    readings: [Reading(reading: "へや", primary: true, acceptedAnswer: true)],
                    partsOfSpeech: ["noun"],
                    componentSubjectIDs: [10, 11],
                    meaningMnemonic: "A room has parts and a roof.",
                    readingMnemonic: "Remember へや.",
                    contextSentences: [ContextSentence(en: "This is my room.", ja: "これは私の部屋です。")],
                    pronunciationAudios: [],
                    lessonPosition: 0,
                    spacedRepetitionSystemID: 1
                )
            )
        )
    }

    private func makeKanjiOfficialWithAlternateHeyaReading() -> SubjectData {
        SubjectData(
            id: 4,
            object: "kanji",
            url: "https://api.wanikani.com/v2/subjects/4",
            dataUpdatedAt: nil,
            data: .kanji(
                KanjiData(
                    createdAt: Date(timeIntervalSince1970: 1_700_000_000),
                    level: 35,
                    slug: "曹",
                    documentURL: "https://www.wanikani.com/kanji/曹",
                    characters: "曹",
                    meanings: [Meaning(meaning: "Official", primary: true, acceptedAnswer: true)],
                    auxiliaryMeanings: [],
                    readings: [
                        Reading(reading: "そう", primary: true, acceptedAnswer: true, type: "onyomi"),
                        Reading(reading: "へや", primary: false, acceptedAnswer: false, type: "kunyomi")
                    ],
                    componentSubjectIDs: [],
                    amalgamationSubjectIDs: [],
                    visuallySimilarSubjectIDs: [],
                    meaningMnemonic: "Remember Official.",
                    meaningHint: nil,
                    readingMnemonic: "Remember そう.",
                    readingHint: nil,
                    lessonPosition: 1,
                    spacedRepetitionSystemID: 1
                )
            )
        )
    }

    private func makeMatchingKanji(id: Int, slug: String, meaning: String) -> SubjectData {
        SubjectData(
            id: id,
            object: "kanji",
            url: "https://api.wanikani.com/v2/subjects/\(id)",
            dataUpdatedAt: nil,
            data: .kanji(
                KanjiData(
                    createdAt: Date(timeIntervalSince1970: 1_700_000_000),
                    level: 1,
                    slug: slug,
                    documentURL: "https://www.wanikani.com/kanji/\(slug)",
                    characters: "共",
                    meanings: [Meaning(meaning: meaning, primary: true, acceptedAnswer: true)],
                    auxiliaryMeanings: [],
                    readings: [
                        Reading(reading: "きょう", primary: true, acceptedAnswer: true, type: "onyomi")
                    ],
                    componentSubjectIDs: [],
                    amalgamationSubjectIDs: [],
                    visuallySimilarSubjectIDs: [],
                    meaningMnemonic: "Remember \(meaning).",
                    meaningHint: nil,
                    readingMnemonic: "Remember きょう.",
                    readingHint: nil,
                    lessonPosition: 0,
                    spacedRepetitionSystemID: 1
                )
            )
        )
    }

    private func makeMatchingVocabulary(
        id: Int,
        object: String,
        slug: String,
        characters: String,
        meaning: String
    ) -> SubjectData {
        SubjectData(
            id: id,
            object: object,
            url: "https://api.wanikani.com/v2/subjects/\(id)",
            dataUpdatedAt: nil,
            data: .vocabulary(
                VocabularyData(
                    createdAt: Date(timeIntervalSince1970: 1_700_000_000),
                    level: 1,
                    slug: slug,
                    documentURL: "https://www.wanikani.com/vocabulary/\(slug)",
                    characters: characters,
                    meanings: [Meaning(meaning: meaning, primary: true, acceptedAnswer: true)],
                    auxiliaryMeanings: [],
                    readings: [Reading(reading: characters, primary: true, acceptedAnswer: true)],
                    partsOfSpeech: ["noun"],
                    componentSubjectIDs: [],
                    meaningMnemonic: "Remember \(meaning).",
                    readingMnemonic: "Remember \(characters).",
                    contextSentences: [],
                    pronunciationAudios: [],
                    lessonPosition: 0,
                    spacedRepetitionSystemID: 1
                )
            )
        )
    }

    private func makeMatchingRadicals(count: Int) -> [SubjectData] {
        (0..<count).map { offset in
            makeRadical(
                id: 10_000 + offset,
                level: 1,
                characters: "一",
                slug: "volume-match-\(offset)",
                meaning: "Volume Match \(offset)",
                lessonPosition: offset
            )
        }
    }

    private func makeAssignment(
        subjectID: Int,
        subjectType: SubjectType = .radical,
        srsStage: Int,
        startedAt: Date?,
        burnedAt: Date? = nil
    ) -> Assignment {
        Assignment(
            id: subjectID + 100,
            object: "assignment",
            url: "https://api.wanikani.com/v2/assignments/\(subjectID + 100)",
            dataUpdatedAt: nil,
            data: AssignmentData(
                createdAt: Date(timeIntervalSince1970: 100),
                subjectID: subjectID,
                subjectType: subjectType,
                srsStage: srsStage,
                unlockedAt: Date(timeIntervalSince1970: 100),
                startedAt: startedAt,
                burnedAt: burnedAt
            )
        )
    }

    private func makeAssignmentSnapshot(
        subjectID: Int,
        srsStage: Int,
        startedAt: Date?,
        burnedAt: Date? = nil
    ) -> AssignmentSnapshot {
        AssignmentSnapshot(
            id: subjectID + 100,
            subjectID: subjectID,
            subjectType: .radical,
            srsStage: srsStage,
            availableAt: nil,
            unlockedAt: Date(timeIntervalSince1970: 100),
            startedAt: startedAt,
            passedAt: nil,
            burnedAt: burnedAt,
            hidden: false
        )
    }
}
