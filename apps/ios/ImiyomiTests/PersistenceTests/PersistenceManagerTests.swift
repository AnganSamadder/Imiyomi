import XCTest
import SwiftData
@testable import WaniKaniCore

@MainActor
final class PersistenceManagerTests: XCTestCase {
    var sut: PersistenceManager!

    override func setUp() {
        super.setUp()
        sut = PersistenceManager(inMemory: true)
    }

    override func tearDown() {
        sut = nil
        super.tearDown()
    }

    func test_init_createsContainer() {
        XCTAssertNotNil(sut.container)
        XCTAssertNotNil(sut.context)
    }

    func test_saveUser_persistsUser() throws {
        // Given
        let user = User.mock()

        // When
        sut.saveUser(user)

        // Then
        let fetchedUser = sut.fetchUser()
        XCTAssertNotNil(fetchedUser)
        XCTAssertEqual(fetchedUser?.id, user.id)
        XCTAssertEqual(fetchedUser?.username, user.username)
    }

    func test_fetchUser_returnsNilWhenEmpty() {
        let fetchedUser = sut.fetchUser()
        XCTAssertNil(fetchedUser)
    }

    func test_pendingReviewCRUD_andHalfCompletionCount() throws {
        let pending = PendingReviewSnapshot(
            assignmentID: 100,
            subjectID: 200,
            subjectType: "kanji",
            hasReadings: true,
            meaningCompleted: true,
            readingCompleted: false,
            incorrectMeaningAnswers: 1,
            incorrectReadingAnswers: 0,
            updatedAt: Date()
        )

        try sut.upsertPendingReview(pending)
        XCTAssertEqual(sut.fetchPendingReview(assignmentID: 100)?.isHalfComplete, true)
        XCTAssertEqual(sut.countHalfCompletions(), 1)

        try sut.deletePendingReview(assignmentID: 100)
        XCTAssertNil(sut.fetchPendingReview(assignmentID: 100))
        XCTAssertEqual(sut.countHalfCompletions(), 0)
    }

    func test_saveStudyMaterialSnapshot_andFetch() throws {
        let snapshot = StudyMaterialSnapshot(
            subjectID: 300,
            meaningNote: "Meaning note",
            readingNote: "Reading note",
            meaningSynonyms: ["Alias"],
            updatedAt: Date()
        )

        try sut.saveStudyMaterialSnapshot(snapshot)

        let loaded = sut.fetchStudyMaterial(subjectID: 300)
        XCTAssertEqual(loaded?.meaningNote, "Meaning note")
        XCTAssertEqual(loaded?.readingNote, "Reading note")
        XCTAssertEqual(loaded?.meaningSynonyms, ["Alias"])
    }

    func test_saveSubjects_persistsRelationshipAndDetailFields() {
        let createdAt = Date()
        let subject = SubjectData(
            id: 999,
            object: "vocabulary",
            url: "https://api.wanikani.com/v2/subjects/999",
            dataUpdatedAt: createdAt,
            data: .vocabulary(
                VocabularyData(
                    createdAt: createdAt,
                    level: 12,
                    slug: "ことば",
                    hiddenAt: nil,
                    documentURL: "https://www.wanikani.com/vocabulary/%E8%A8%80%E8%91%89",
                    characters: "言葉",
                    meanings: [Meaning(meaning: "Word", primary: true, acceptedAnswer: true)],
                    auxiliaryMeanings: [],
                    readings: [Reading(reading: "ことば", primary: true, acceptedAnswer: true)],
                    partsOfSpeech: ["noun"],
                    componentSubjectIDs: [111, 222],
                    meaningMnemonic: "Meaning mnemonic",
                    readingMnemonic: "Reading mnemonic",
                    contextSentences: [
                        ContextSentence(en: "Words matter.", ja: "言葉は大事です。")
                    ],
                    pronunciationAudios: [
                        PronunciationAudio(url: "https://audio.example/test.mp3", contentType: "audio/mpeg")
                    ],
                    lessonPosition: 1,
                    spacedRepetitionSystemID: 1
                )
            )
        )

        sut.saveSubjects([subject])
        let snapshot = sut.fetchSubjectSnapshot(id: 999)

        XCTAssertEqual(snapshot?.componentSubjectIDs, [111, 222])
        XCTAssertEqual(snapshot?.partsOfSpeech, ["noun"])
        XCTAssertEqual(snapshot?.contextSentences.count, 1)
        XCTAssertEqual(snapshot?.pronunciationAudios.count, 1)
    }

    func test_saveSubjects_preservesImageBearingRadicalArtwork() {
        let image = CharacterImage(
            url: "https://files.wanikani.com/character-images/beggar.png",
            contentType: "image/png",
            metadata: ImageMetadata(inlineStyles: false)
        )
        let subject = SubjectData(
            id: 1_001,
            object: "radical",
            url: "https://api.wanikani.com/v2/subjects/1001",
            dataUpdatedAt: nil,
            data: .radical(
                RadicalData(
                    createdAt: Date(timeIntervalSince1970: 1_700_000_000),
                    level: 4,
                    slug: "beggar",
                    documentURL: "https://www.wanikani.com/radicals/beggar",
                    characters: nil,
                    characterImages: [image],
                    meanings: [Meaning(meaning: "Beggar", primary: true, acceptedAnswer: true)],
                    auxiliaryMeanings: [],
                    amalgamationSubjectIDs: [],
                    meaningMnemonic: "Remember the beggar.",
                    lessonPosition: 4,
                    spacedRepetitionSystemID: 1
                )
            )
        )

        sut.saveSubjects([subject])
        let snapshot = sut.fetchSubjectSnapshot(id: 1_001)

        XCTAssertNil(snapshot?.characters)
        XCTAssertEqual(snapshot?.characterImages, [image])
        XCTAssertEqual(snapshot?.preferredCharacterImageURL?.absoluteString, image.url)
    }

    func test_clearAccountData_removesUserScopedCachesAndResumeState() throws {
        sut.saveUser(.mock())
        sut.saveAssignments([
            Assignment(
                id: 1,
                object: "assignment",
                url: "",
                dataUpdatedAt: nil,
                data: AssignmentData(
                    createdAt: Date(),
                    subjectID: 2,
                    subjectType: .radical,
                    srsStage: 1,
                    unlockedAt: Date(),
                    startedAt: Date(),
                    availableAt: Date()
                )
            )
        ])
        try sut.saveSubmittedReview(
            Review(
                id: 0,
                object: "review",
                url: "",
                dataUpdatedAt: nil,
                data: ReviewData(
                    createdAt: Date(),
                    assignmentID: 1,
                    subjectID: 2,
                    spacedRepetitionSystemID: 1,
                    startingSRSStage: 1,
                    endingSRSStage: 2,
                    incorrectMeaningAnswers: 0,
                    incorrectReadingAnswers: 0
                )
            )
        )
        try sut.upsertPendingReview(
            PendingReviewSnapshot(
                assignmentID: 1,
                subjectID: 2,
                subjectType: "radical",
                hasReadings: false,
                meaningCompleted: true,
                readingCompleted: false,
                incorrectMeaningAnswers: 0,
                incorrectReadingAnswers: 0,
                updatedAt: Date()
            )
        )

        try sut.clearAccountData()

        XCTAssertNil(sut.fetchUser())
        XCTAssertTrue(sut.fetchAssignmentSnapshots().isEmpty)
        XCTAssertTrue(sut.fetchPendingReviews().isEmpty)
        XCTAssertTrue(sut.fetchDailyReviewCounts(from: .distantPast, to: .distantFuture).isEmpty)
    }

    func test_accountModelReadback_clearAndVerify_coversEverySchemaFamily() throws {
        try seedEveryAccountSchemaFamily()

        let before = try sut.accountModelReadback()

        XCTAssertEqual(before.userCount, 1)
        XCTAssertEqual(before.subjectCount, 1)
        XCTAssertEqual(before.meaningCount, 2)
        XCTAssertEqual(before.assignmentCount, 1)
        XCTAssertEqual(before.reviewCount, 1)
        XCTAssertEqual(before.pendingReviewCount, 1)
        XCTAssertEqual(before.reviewMutationCount, 1)
        XCTAssertEqual(before.reviewSessionCount, 1)
        XCTAssertEqual(before.studyMaterialCount, 1)
        XCTAssertEqual(before.companionQueueItemCount, 1)
        XCTAssertEqual(
            Set(before.residualFamilies.keys),
            Set(AccountPersistenceSchemaFamily.allCases)
        )

        try sut.clearAccountData()
        let verified = try sut.verifyAccountModelsAreEmpty()

        XCTAssertTrue(verified.isEmpty)
        for family in AccountPersistenceSchemaFamily.allCases {
            XCTAssertEqual(verified[family], 0, "Expected zero rows for \(family.rawValue)")
        }
    }

    func test_accountSchemaRegistry_configuredModelsHaveExactlyOneReadbackFamily() {
        let configuredFamilies = PersistenceManager.configuredAccountSchemaFamilies
        let configuredModelIdentities = PersistenceManager.configuredAccountSchemaModelIdentities

        XCTAssertEqual(configuredFamilies.count, AccountPersistenceSchemaFamily.allCases.count)
        XCTAssertEqual(Set(configuredFamilies), Set(AccountPersistenceSchemaFamily.allCases))
        XCTAssertEqual(configuredModelIdentities.count, configuredFamilies.count)
        XCTAssertEqual(Set(configuredModelIdentities).count, configuredModelIdentities.count)
    }

    func test_fetchReviewSession_whenStoredEnvelopeIsKnownVersionOne_decodesLegacySnapshot() throws {
        let legacy = ReviewSessionSnapshot.empty(version: 1)
        let data = try JSONEncoder().encode(legacy)
        sut.context.insert(
            PersistentReviewSession(
                version: 1,
                snapshotData: data,
                updatedAt: legacy.savedAt
            )
        )
        try sut.save()

        XCTAssertEqual(try sut.fetchReviewSession(), legacy)
    }

    func test_saveReviewSession_whenSnapshotContainsLocalResourceBundle_roundTripsThroughCodableStore() throws {
        let savedAt = Date(timeIntervalSince1970: 1_777_777_777.125)
        let subject = SubjectSnapshot(
            id: 420,
            object: "vocabulary",
            characters: "言葉",
            slug: "ことば",
            level: 12,
            lessonPosition: 7,
            documentURL: "https://www.wanikani.com/vocabulary/%E8%A8%80%E8%91%89",
            meanings: [
                MeaningSnapshot(meaning: "Word", primary: true, acceptedAnswer: true),
                MeaningSnapshot(meaning: "Language", primary: false, acceptedAnswer: true)
            ],
            readings: [
                ReadingSnapshot(reading: "ことば", primary: true, acceptedAnswer: true)
            ],
            meaningMnemonic: "A complete local meaning mnemonic.",
            readingMnemonic: "A complete local reading mnemonic.",
            contextSentences: [
                ContextSentence(en: "Words matter.", ja: "言葉は大事です。")
            ],
            componentSubjectIDs: [111, 222],
            partsOfSpeech: ["noun"],
            catalogState: .inReviews
        )
        let prompt = ReviewSessionQueueEntrySnapshot(
            assignmentID: 42,
            subjectID: subject.id,
            subjectType: subject.object,
            questionType: "Meaning",
            readyAtStep: 0,
            srsStage: 4,
            availableAt: savedAt.addingTimeInterval(-3_600),
            unlockedAt: savedAt.addingTimeInterval(-86_400),
            startedAt: savedAt.addingTimeInterval(-43_200),
            passedAt: nil,
            burnedAt: nil,
            hidden: false
        )
        let session = ReviewSessionSnapshot(
            state: "loaded",
            phase: "answering",
            queuePolicy: "normal",
            currentItem: prompt,
            currentPromptSource: "ready",
            unseenQueue: [],
            activeQueue: [],
            readyOrder: [prompt.key],
            sessionItems: [
                ReviewSessionProgressSnapshot(
                    assignmentID: prompt.assignmentID,
                    subjectID: subject.id,
                    subjectType: subject.object,
                    incorrectMeaningAnswers: 1,
                    incorrectReadingAnswers: 0,
                    meaningCorrect: false,
                    readingCorrect: false,
                    hasReadings: true,
                    pendingUpdatedAt: savedAt.addingTimeInterval(-30)
                )
            ],
            stepCount: 3,
            userAnswer: "Lang",
            lastAnswerCorrect: nil,
            answerFeedbackHint: nil,
            submissionError: nil,
            retryAvailableAt: savedAt.addingTimeInterval(60),
            pendingCommitAssignmentID: nil,
            attemptHistory: [],
            undo: nil,
            canUndo: false,
            isRetryingUndoPersistence: false,
            isWrapUpEnabled: true,
            wrapUpRemainingCount: 9,
            timerModeEnabled: true,
            pendingHalfCompletionCount: 1,
            pronunciationRandomOffset: 17,
            localResourceBundle: ReviewSessionLocalResourceBundle(subjects: [subject]),
            savedAt: savedAt
        )

        try sut.saveReviewSession(session)
        let restored = try XCTUnwrap(sut.fetchReviewSession())

        XCTAssertEqual(restored, session)
        XCTAssertEqual(restored.localResourceBundle, session.localResourceBundle)
        XCTAssertEqual(try restored.validatedLocalSubjects(), [subject.id: subject])
    }

    func test_fetchReviewSession_whenStoredEnvelopeVersionIsUnknown_failsClosed() throws {
        let unknown = ReviewSessionSnapshot.empty(version: 99)
        let data = try JSONEncoder().encode(unknown)
        sut.context.insert(
            PersistentReviewSession(
                version: 99,
                snapshotData: data,
                updatedAt: unknown.savedAt
            )
        )
        try sut.save()

        XCTAssertThrowsError(try sut.fetchReviewSession()) { error in
            XCTAssertEqual(error as? ReviewMutationError, .unsupportedVersion(99))
        }
    }

    func test_verifyAccountModelsAreEmpty_whenResidualMeaningExists_failsWithExactReadback() throws {
        sut.context.insert(
            PersistentMeaning(meaning: "Orphan", primary: true, acceptedAnswer: true)
        )
        try sut.save()

        XCTAssertThrowsError(try sut.verifyAccountModelsAreEmpty()) { error in
            guard case AccountPersistenceReadbackError.residualRows(let readback) = error else {
                return XCTFail("Expected residual-row verification error, got \(error)")
            }
            XCTAssertEqual(readback.residualFamilies, [.meaning: 1])
            XCTAssertEqual(readback.meaningCount, 1)
            XCTAssertFalse(readback.isEmpty)
        }
    }

    private func seedEveryAccountSchemaFamily() throws {
        let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
        sut.context.insert(PersistentUser(from: .mock()))
        sut.context.insert(
            PersistentSubject(
                id: 2,
                object: "radical",
                url: "https://api.wanikani.com/v2/subjects/2",
                dataUpdatedAt: timestamp,
                level: 1,
                slug: "ground",
                documentURL: "https://www.wanikani.com/radicals/ground",
                hiddenAt: nil,
                characters: "一",
                meanings: [
                    PersistentMeaning(meaning: "Ground", primary: true, acceptedAnswer: true)
                ],
                readings: []
            )
        )
        sut.context.insert(
            PersistentMeaning(meaning: "Orphan", primary: false, acceptedAnswer: false)
        )
        sut.context.insert(
            PersistentAssignment(
                from: Assignment(
                    id: 1,
                    object: "assignment",
                    url: "",
                    dataUpdatedAt: nil,
                    data: AssignmentData(
                        createdAt: timestamp,
                        subjectID: 2,
                        subjectType: .radical,
                        srsStage: 1,
                        unlockedAt: timestamp,
                        startedAt: timestamp,
                        availableAt: timestamp
                    )
                )
            )
        )
        sut.context.insert(
            PersistentReview(
                from: Review(
                    id: 3,
                    object: "review",
                    url: "",
                    dataUpdatedAt: nil,
                    data: ReviewData(
                        createdAt: timestamp,
                        assignmentID: 1,
                        subjectID: 2,
                        spacedRepetitionSystemID: 1,
                        startingSRSStage: 1,
                        endingSRSStage: 2,
                        incorrectMeaningAnswers: 0,
                        incorrectReadingAnswers: 0
                    )
                )
            )
        )
        sut.context.insert(
            PersistentPendingReview(
                assignmentID: 1,
                subjectID: 2,
                subjectType: "radical",
                hasReadings: false,
                meaningCompleted: true,
                readingCompleted: false,
                incorrectMeaningAnswers: 0,
                incorrectReadingAnswers: 0,
                updatedAt: timestamp
            )
        )
        sut.context.insert(
            PersistentReviewMutation(
                assignmentID: 1,
                version: 1,
                payloadData: Data([0x01]),
                phase: "pending",
                acceptedResultData: nil,
                statusMessage: nil,
                retryAvailableAt: nil,
                updatedAt: timestamp
            )
        )
        sut.context.insert(
            PersistentReviewSession(
                version: 1,
                snapshotData: Data([0x02]),
                updatedAt: timestamp
            )
        )
        sut.context.insert(
            PersistentStudyMaterial(
                subjectID: 2,
                meaningNote: "note",
                readingNote: nil,
                meaningSynonyms: ["earth"],
                updatedAt: timestamp
            )
        )
        sut.context.insert(
            PersistentCompanionQueueItem(
                assignmentID: 1,
                subjectID: 2,
                subjectType: "radical",
                questionType: "Meaning"
            )
        )
        try sut.save()
    }
}
