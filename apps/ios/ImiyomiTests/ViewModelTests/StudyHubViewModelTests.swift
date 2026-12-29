import XCTest
import Testing
import SwiftUI
import WaniKaniCore
@testable import WaniKani

@MainActor
final class StudyHubViewModelTests: XCTestCase {
    func test_settingsUpdates_persistBoundedStudyPreferences() async {
        let repository = MockSettingsRepository(
            settings: StudySettingsSnapshot(
                pronunciationVoicePreference: .preferMasculine,
                lessonAudioAutoplay: true,
                reviewAudioAutoplay: false,
                extraStudyAudioAutoplay: false,
                lessonBatchSize: 5,
                maximumDailyLessons: 15,
                interleaveAdvancedLessons: true,
                reviewSRSUpdateIndicator: true,
                reviewPresentationOrder: .shuffled,
                notificationsEnabled: false,
                undoButtonEnabled: true,
                lastSyncDate: nil
            )
        )
        let notifications = MockNotificationPermissionManager(state: .authorized)
        let sut = SettingsHubViewModel(repository: repository, notificationManager: notifications)

        await sut.load()
        await sut.setPronunciationVoicePreference(.feminineOnly)
        await sut.setLessonAudioAutoplay(false)
        await sut.setReviewAudioAutoplay(true)
        await sut.setExtraStudyAudioAutoplay(true)
        await sut.setLessonBatchSize(10)
        await sut.setMaximumDailyLessons(101)
        await sut.setInterleaveAdvancedLessons(false)
        await sut.setReviewSRSUpdateIndicator(false)
        await sut.setReviewPresentationOrder(.apprenticeFirst)
        await sut.setNotificationsEnabled(true)
        await sut.setUndoButtonEnabled(false)

        XCTAssertEqual(
            repository.savedSettings,
            StudySettingsSnapshot(
                pronunciationVoicePreference: .feminineOnly,
                lessonAudioAutoplay: false,
                reviewAudioAutoplay: true,
                extraStudyAudioAutoplay: true,
                lessonBatchSize: 10,
                maximumDailyLessons: 100,
                interleaveAdvancedLessons: false,
                reviewSRSUpdateIndicator: false,
                reviewPresentationOrder: .apprenticeFirst,
                notificationsEnabled: true,
                undoButtonEnabled: false,
                lastSyncDate: nil
            )
        )
    }

    func test_notifications_enableRequestsPermissionAndPersistsWhenGranted() async {
        let repository = MockSettingsRepository(settings: makeSettings(notificationsEnabled: false))
        let notifications = MockNotificationPermissionManager(state: .notRequested, grantsRequest: true)
        let sut = SettingsHubViewModel(repository: repository, notificationManager: notifications)

        await sut.load()
        await sut.setNotificationsEnabled(true)

        XCTAssertTrue(notifications.requestAuthorizationCalled)
        XCTAssertEqual(sut.notificationPermissionState, .authorized)
        XCTAssertTrue(sut.notificationsEnabled)
        XCTAssertTrue(repository.savedSettings?.notificationsEnabled == true)
    }

    func test_notifications_enableWhenDeniedStaysOffAndExplainsSystemSettings() async {
        let repository = MockSettingsRepository(settings: makeSettings(notificationsEnabled: false))
        let notifications = MockNotificationPermissionManager(state: .denied, grantsRequest: false)
        let sut = SettingsHubViewModel(repository: repository, notificationManager: notifications)

        await sut.load()
        await sut.setNotificationsEnabled(true)

        XCTAssertFalse(notifications.requestAuthorizationCalled)
        XCTAssertEqual(sut.notificationPermissionState, .denied)
        XCTAssertFalse(sut.notificationsEnabled)
        XCTAssertEqual(sut.notificationStatusText, "Blocked in iOS Settings")
        XCTAssertTrue(repository.savedSettings?.notificationsEnabled == false)
    }

    func test_notifications_disableCancelsPendingRemindersAndPersists() async {
        let repository = MockSettingsRepository(settings: makeSettings(notificationsEnabled: true))
        let notifications = MockNotificationPermissionManager(state: .authorized)
        let sut = SettingsHubViewModel(repository: repository, notificationManager: notifications)

        await sut.load()
        await sut.setNotificationsEnabled(false)

        XCTAssertTrue(notifications.cancelAllCalled)
        XCTAssertFalse(sut.notificationsEnabled)
        XCTAssertTrue(repository.savedSettings?.notificationsEnabled == false)
    }

    private func makeSettings(notificationsEnabled: Bool) -> StudySettingsSnapshot {
        StudySettingsSnapshot(
            pronunciationVoicePreference: .preferMasculine,
            lessonAudioAutoplay: true,
            reviewAudioAutoplay: false,
            extraStudyAudioAutoplay: false,
            lessonBatchSize: 5,
            notificationsEnabled: notificationsEnabled,
            undoButtonEnabled: true,
            lastSyncDate: nil
        )
    }

    func test_extraStudySession_correctMeaningAndReading_completesModeWithoutMutation() async {
        let subject = SubjectSnapshot(
            id: 100,
            object: "vocabulary",
            characters: "部屋",
            slug: "部屋",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)],
            pronunciationAudios: [
                PronunciationAudio(
                    url: "file:///tmp/extra-study-kenichi.wav",
                    contentType: "audio/wav",
                    metadata: AudioMetadata(
                        gender: "male",
                        sourceID: 1,
                        pronunciation: "へや",
                        voiceActorID: 1,
                        voiceActorName: "Kenichi",
                        voiceDescription: "Fixture voice"
                    )
                ),
                PronunciationAudio(
                    url: "file:///tmp/extra-study-kyoko.wav",
                    contentType: "audio/wav",
                    metadata: AudioMetadata(
                        gender: "female",
                        sourceID: 2,
                        pronunciation: "へや",
                        voiceActorID: 2,
                        voiceActorName: "Kyoko",
                        voiceDescription: "Fixture voice"
                    )
                )
            ]
        )
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [],
                recentMistakes: [subject],
                burnedItems: []
            )
        )
        let settingsRepository = MockStudySettingsRepository(
            settings: StudySettingsSnapshot(
                pronunciationVoicePreference: .feminineOnly,
                lessonAudioAutoplay: false,
                reviewAudioAutoplay: false,
                extraStudyAudioAutoplay: true,
                lessonBatchSize: 5,
                undoButtonEnabled: true,
                lastSyncDate: nil
            )
        )
        let sut = ExtraStudyViewModel(
            repository: repository,
            settingsRepository: settingsRepository
        )

        await sut.load()
        sut.start(mode: .recentMistakes)
        XCTAssertEqual(sut.questionType, .meaning)

        sut.userAnswer = "Room"
        sut.submitAnswer()

        XCTAssertEqual(sut.feedback, .correct)
        XCTAssertEqual(sut.completedQuestionCount, 1)
        sut.continueAfterFeedback()

        XCTAssertEqual(sut.questionType, .reading)
        XCTAssertTrue(sut.shouldAutoplayAudio)
        XCTAssertNil(sut.pronunciationAudioURL, "Audio must remain unavailable until Reading is correct.")
        sut.userAnswer = "heya"
        sut.submitAnswer()

        XCTAssertEqual(sut.currentSubject?.id, 100)
        XCTAssertEqual(sut.feedback, .correct)
        XCTAssertEqual(sut.pronunciationAudioURL?.absoluteString, "file:///tmp/extra-study-kyoko.wav")
        XCTAssertEqual(sut.completedQuestionCount, 2)
        XCTAssertEqual(repository.fetchCount, 1)

        sut.continueAfterFeedback()

        XCTAssertFalse(sut.isStudying)
        XCTAssertEqual(sut.completedMode, .recentMistakes)
        XCTAssertEqual(sut.completedSubjectCount, 1)
        XCTAssertEqual(sut.completionProgressText, "Completed 1 subject and 2 questions")
        XCTAssertEqual(sut.completedLessonReplaySeed?.orderedSubjectIDs, [100])
        XCTAssertEqual(sut.completedLessonReplaySeed?.subjects, [subject])
        XCTAssertEqual(repository.fetchCount, 1)
    }

    func test_extraStudySession_incorrectMeaning_retriesSameQuestion() async {
        let subject = SubjectSnapshot(
            id: 101,
            object: "radical",
            characters: "人",
            slug: "person",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Person", primary: true, acceptedAnswer: true)],
            readings: []
        )
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [subject],
                recentMistakes: [],
                burnedItems: []
            )
        )
        let sut = ExtraStudyViewModel(repository: repository)

        await sut.load()
        sut.start(mode: .recentLessons)
        sut.userAnswer = "Tree"
        sut.submitAnswer()

        XCTAssertEqual(sut.feedback, .incorrect(expected: "Person"))
        XCTAssertEqual(sut.currentSubject?.id, 101)
        XCTAssertEqual(sut.questionType, .meaning)
        XCTAssertEqual(sut.completedQuestionCount, 0)

        sut.continueAfterFeedback()

        XCTAssertEqual(sut.feedback, .none)
        XCTAssertEqual(sut.userAnswer, "")
        XCTAssertEqual(sut.currentSubject?.id, 101)
        XCTAssertEqual(sut.questionType, .meaning)
    }

    func test_extraStudySession_mixedSubjectQueue_exposesDistinctItemAndQuestionProgress() async {
        let radical = makeMeaningOnlyExtraStudySubject(id: 111, meaning: "Person")
        let vocabulary = SubjectSnapshot(
            id: 112,
            object: "vocabulary",
            characters: "部屋",
            slug: "room",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)]
        )
        let sut = ExtraStudyViewModel(
            repository: MockExtraStudyRepository(
                snapshot: ExtraStudySnapshot(
                    recentLessons: [radical, vocabulary],
                    recentMistakes: [radical, vocabulary],
                    burnedItems: []
                )
            )
        )

        await sut.load()

        XCTAssertEqual(sut.availabilityProgressText(for: .recentLessons), "2 of 2 items left")
        XCTAssertEqual(sut.availabilityProgressText(for: .recentMistakes), "2 mistakes in the last 24 hours")

        sut.start(mode: .recentLessons)

        XCTAssertEqual(sut.totalSubjectCount, 2)
        XCTAssertEqual(sut.totalQuestionCount, 3)
        XCTAssertEqual(sut.subjectProgressText, "Subjects: 0 of 2 complete")
        XCTAssertEqual(sut.questionProgressText, "Questions: 0 of 3 complete")
        XCTAssertEqual(sut.remainingItemProgressText, "2 of 2 items left")

        sut.userAnswer = "Person"
        sut.submitAnswer()

        XCTAssertEqual(sut.subjectProgressText, "Subjects: 0 of 2 complete")
        XCTAssertEqual(sut.questionProgressText, "Questions: 1 of 3 complete")
        XCTAssertEqual(sut.remainingItemProgressText, "2 of 2 items left")

        sut.continueAfterFeedback()

        XCTAssertEqual(sut.subjectProgressText, "Subjects: 1 of 2 complete")
        XCTAssertEqual(sut.questionProgressText, "Questions: 1 of 3 complete")
        XCTAssertEqual(sut.remainingItemProgressText, "1 of 2 items left")
    }

    func test_extraStudySession_rejectedOnlyReading_restoresAndCompletesAsMeaningOnly() async {
        let subject = SubjectSnapshot(
            id: 117,
            object: "vocabulary",
            characters: "部屋",
            slug: "room",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: false)]
        )
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [subject],
                recentMistakes: [],
                burnedItems: []
            )
        )
        let store = InMemoryExtraStudySessionStore()
        let initial = ExtraStudyViewModel(repository: repository, sessionStore: store)

        await initial.load()
        initial.start(mode: .recentLessons)

        XCTAssertEqual(initial.totalQuestionCount, 1)
        XCTAssertEqual(initial.subjectProgressText, "Subjects: 0 of 1 complete")
        XCTAssertEqual(initial.questionProgressText, "Questions: 0 of 1 complete")

        initial.userAnswer = "Room"
        initial.submitAnswer()

        let restored = ExtraStudyViewModel(repository: repository, sessionStore: store)
        await restored.load()

        XCTAssertEqual(restored.feedback, .correct)
        XCTAssertEqual(restored.totalQuestionCount, 1)
        XCTAssertEqual(restored.primaryActionTitle, "Finish")

        restored.continueAfterFeedback()

        XCTAssertFalse(restored.isStudying)
        XCTAssertEqual(restored.completedMode, .recentLessons)
        XCTAssertEqual(restored.completedQuestionCount, 1)
        XCTAssertEqual(restored.completedSubjectCount, 1)
    }

    func test_extraStudySession_auxiliaryAndQuestionKindAnswers_preserveNonGradedRetrySemantics() async {
        let subject = SubjectSnapshot(
            id: 113,
            object: "vocabulary",
            characters: "部屋",
            slug: "room",
            level: 1,
            meanings: [
                MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true),
                MeaningSnapshot(meaning: "Lodging", primary: false, acceptedAnswer: true)
            ],
            readings: [
                ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true),
                ReadingSnapshot(reading: "へい", primary: false, acceptedAnswer: true)
            ],
            auxiliaryMeanings: [
                AuxiliaryMeaning(meaning: "Chamber", type: "whitelist"),
                AuxiliaryMeaning(meaning: "House", type: "blacklist"),
                AuxiliaryMeaning(meaning: "Case Variant", type: "Whitelist")
            ]
        )
        let sut = ExtraStudyViewModel(
            repository: MockExtraStudyRepository(
                snapshot: ExtraStudySnapshot(
                    recentLessons: [subject],
                    recentMistakes: [],
                    burnedItems: []
                )
            )
        )

        await sut.load()
        sut.start(mode: .recentLessons)

        sut.userAnswer = "heya"
        sut.submitAnswer()

        XCTAssertEqual(sut.feedback, .guidance(.useMeaningNotReading))
        XCTAssertNil(sut.auxiliaryFeedback)
        XCTAssertEqual(sut.completedQuestionCount, 0)
        XCTAssertEqual(sut.completedSubjectCount, 0)
        sut.continueAfterFeedback()
        XCTAssertEqual(sut.questionType, .meaning)

        sut.userAnswer = "House"
        sut.submitAnswer()

        XCTAssertEqual(sut.feedback, .incorrect(expected: "Room"))
        XCTAssertEqual(sut.auxiliaryFeedback, .rejectedMeaning)
        XCTAssertEqual(sut.completedQuestionCount, 0)
        sut.continueAfterFeedback()

        sut.userAnswer = "Case Variant"
        sut.submitAnswer()

        XCTAssertEqual(
            sut.feedback,
            .incorrect(expected: "Room"),
            "Only exact official auxiliary types may participate in answer grading."
        )
        XCTAssertNil(sut.auxiliaryFeedback)
        XCTAssertEqual(sut.completedQuestionCount, 0)
        sut.continueAfterFeedback()

        sut.userAnswer = "Chamber"
        sut.submitAnswer()

        XCTAssertEqual(sut.feedback, .correct)
        XCTAssertEqual(sut.auxiliaryFeedback, .acceptedAlternativeMeaning)
        XCTAssertEqual(sut.completedQuestionCount, 1)
        sut.continueAfterFeedback()
        XCTAssertEqual(sut.questionType, .reading)

        sut.userAnswer = "House"
        sut.submitAnswer()

        XCTAssertEqual(
            sut.feedback,
            .guidance(.useReadingNotMeaning),
            "A blacklisted meaning is rejected only by Meaning grading, not misgraded as a Reading."
        )
        XCTAssertNil(sut.auxiliaryFeedback)
        XCTAssertEqual(sut.completedQuestionCount, 1)
        sut.continueAfterFeedback()

        sut.userAnswer = "Room"
        sut.submitAnswer()

        XCTAssertEqual(sut.feedback, .guidance(.useReadingNotMeaning))
        XCTAssertEqual(sut.completedQuestionCount, 1)
        sut.continueAfterFeedback()
        XCTAssertEqual(sut.questionType, .reading)

        sut.userAnswer = "へい"
        sut.submitAnswer()

        XCTAssertEqual(sut.feedback, .correct, "A non-primary accepted reading needs only one answer.")
        XCTAssertEqual(sut.completedQuestionCount, 2)
    }



    func test_extraStudySessionSubject_newAndLegacyJSONPreserveBackwardCompatibleDetailContent() throws {
        let subject = SubjectSnapshot(
            id: 117,
            object: "radical",
            characters: nil,
            characterImages: [
                CharacterImage(
                    url: "file:///tmp/extra-study-radical.png",
                    contentType: "image/png"
                )
            ],
            slug: "leaf",
            level: 4,
            meanings: [MeaningSnapshot(meaning: "Leaf", primary: true, acceptedAnswer: true)],
            readings: [],
            meaningMnemonic: "Picture a leaf.",
            meaningHint: "It grows on a tree.",
            readingMnemonic: "No reading is required.",
            readingHint: "Radicals are meaning-only.",
            contextSentences: [ContextSentence(en: "A leaf.", ja: "葉。")]
        )

        let stored = ExtraStudySessionSubject(subject: subject)
        let encoded = try JSONEncoder().encode(stored)
        let decoded = try JSONDecoder().decode(ExtraStudySessionSubject.self, from: encoded)
        let restored = decoded.subject

        XCTAssertEqual(decoded, stored)
        XCTAssertEqual(restored.characterImages, subject.characterImages)
        XCTAssertEqual(restored.meaningMnemonic, subject.meaningMnemonic)
        XCTAssertEqual(restored.meaningHint, subject.meaningHint)
        XCTAssertEqual(restored.readingMnemonic, subject.readingMnemonic)
        XCTAssertEqual(restored.readingHint, subject.readingHint)
        XCTAssertEqual(restored.contextSentences, subject.contextSentences)

        let legacyJSON = Data(
            #"""
            {
              "id": 118,
              "object": "radical",
              "characters": "木",
              "slug": "tree",
              "level": 2,
              "meanings": [
                {
                  "text": "Tree",
                  "isPrimary": true,
                  "isAcceptedAnswer": true
                }
              ],
              "readings": [],
              "pronunciationAudios": [],
              "auxiliaryMeanings": null,
              "partsOfSpeech": null
            }
            """#.utf8
        )
        let legacy = try JSONDecoder().decode(ExtraStudySessionSubject.self, from: legacyJSON)

        XCTAssertNil(legacy.characterImages)
        XCTAssertNil(legacy.meaningMnemonic)
        XCTAssertNil(legacy.meaningHint)
        XCTAssertNil(legacy.readingMnemonic)
        XCTAssertNil(legacy.readingHint)
        XCTAssertNil(legacy.contextSentences)
        XCTAssertEqual(legacy.subject.characters, "木")
        XCTAssertEqual(legacy.subject.primaryMeaning, "Tree")
        XCTAssertTrue(legacy.subject.characterImages.isEmpty)
        XCTAssertTrue(legacy.subject.contextSentences.isEmpty)
    }

    func test_extraStudySession_actionableAnswerHints_doNotAdvanceQuestionProgress() async {
        let smallKanaSubject = SubjectSnapshot(
            id: 114,
            object: "vocabulary",
            characters: "自由",
            slug: "freedom",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Freedom", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "じゅう", primary: true, acceptedAnswer: true)]
        )
        let verbSubject = SubjectSnapshot(
            id: 115,
            object: "vocabulary",
            characters: "入る",
            slug: "enter",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "To Enter", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "はいる", primary: true, acceptedAnswer: true)],
            partsOfSpeech: ["godan verb", "intransitive verb"]
        )
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [verbSubject],
                recentMistakes: [smallKanaSubject],
                burnedItems: []
            )
        )

        let verbSession = ExtraStudyViewModel(repository: repository)
        await verbSession.load()
        verbSession.start(mode: .recentLessons)
        verbSession.userAnswer = "enter"
        verbSession.submitAnswer()

        XCTAssertEqual(verbSession.feedback, .guidance(.includeVerbPrefix))
        XCTAssertEqual(verbSession.completedQuestionCount, 0)

        let smallKanaSession = ExtraStudyViewModel(repository: repository)
        await smallKanaSession.load()
        smallKanaSession.start(mode: .recentMistakes)
        smallKanaSession.userAnswer = "Freedom"
        smallKanaSession.submitAnswer()
        smallKanaSession.continueAfterFeedback()
        smallKanaSession.userAnswer = "じゆう"
        smallKanaSession.submitAnswer()

        XCTAssertEqual(smallKanaSession.feedback, .guidance(.useSmallKana))
        XCTAssertEqual(smallKanaSession.completedQuestionCount, 1)
        XCTAssertEqual(smallKanaSession.completedSubjectCount, 0)
    }

    func test_extraStudySession_guidanceAndAuxiliaryMeanings_restoreWithoutNetwork() async {
        let subject = SubjectSnapshot(
            id: 116,
            object: "vocabulary",
            characters: "部屋",
            slug: "room",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)],
            auxiliaryMeanings: [AuxiliaryMeaning(meaning: "Chamber", type: "whitelist")],
            partsOfSpeech: ["noun"]
        )
        let store = InMemoryExtraStudySessionStore()
        let initial = ExtraStudyViewModel(
            repository: MockExtraStudyRepository(
                snapshot: ExtraStudySnapshot(
                    recentLessons: [subject],
                    recentMistakes: [],
                    burnedItems: []
                )
            ),
            sessionStore: store
        )

        await initial.load()
        initial.start(mode: .recentLessons)
        initial.userAnswer = "heya"
        initial.submitAnswer()

        XCTAssertEqual(initial.feedback, .guidance(.useMeaningNotReading))
        XCTAssertEqual(store.session?.queueSubjects?.first?.auxiliaryMeanings?.map(\.meaning), ["Chamber"])
        XCTAssertEqual(store.session?.queueSubjects?.first?.partsOfSpeech, ["noun"])

        let restored = ExtraStudyViewModel(
            repository: MockExtraStudyRepository(snapshot: .empty, fetchError: ExtraStudyFixtureError.offline),
            sessionStore: store
        )
        await restored.load()

        XCTAssertEqual(restored.state, .failed("Offline fixture"))
        XCTAssertEqual(restored.feedback, .guidance(.useMeaningNotReading))
        XCTAssertEqual(restored.totalQuestionCount, 2)
        restored.continueAfterFeedback()
        restored.userAnswer = "Chamber"
        restored.submitAnswer()
        XCTAssertEqual(restored.feedback, .correct)
        XCTAssertEqual(restored.auxiliaryFeedback, .acceptedAlternativeMeaning)

        let feedbackRestored = ExtraStudyViewModel(
            repository: MockExtraStudyRepository(
                snapshot: .empty,
                fetchError: ExtraStudyFixtureError.offline
            ),
            sessionStore: store
        )
        await feedbackRestored.load()

        XCTAssertEqual(feedbackRestored.feedback, .correct)
        XCTAssertEqual(feedbackRestored.auxiliaryFeedback, .acceptedAlternativeMeaning)
        XCTAssertEqual(feedbackRestored.completedQuestionCount, 1)
    }

    func test_extraStudySession_recentMistakes_restoresStableWholeSubjectProgressAndCompletes() async {
        let now = Date(timeIntervalSince1970: 1_725_000_000)
        let vocabulary = SubjectSnapshot(
            id: 201,
            object: "vocabulary",
            characters: "部屋",
            slug: "部屋",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)]
        )
        let radical = SubjectSnapshot(
            id: 202,
            object: "radical",
            characters: "人",
            slug: "person",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Person", primary: true, acceptedAnswer: true)],
            readings: []
        )
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [],
                recentMistakes: [vocabulary, radical],
                burnedItems: []
            )
        )
        let sessionStore = InMemoryExtraStudySessionStore()
        let initialSession = ExtraStudyViewModel(
            repository: repository,
            sessionStore: sessionStore,
            clock: { now }
        )

        await initialSession.load(now: now)
        initialSession.start(mode: .recentMistakes)

        XCTAssertEqual(initialSession.totalSubjectCount, 2)
        XCTAssertEqual(initialSession.totalQuestionCount, 3)
        XCTAssertEqual(initialSession.subjectProgressText, "Subjects: 0 of 2 complete")
        XCTAssertEqual(initialSession.questionProgressText, "Questions: 0 of 3 complete")
        XCTAssertEqual(initialSession.currentModeProgress(at: now), .recentMistakes(count: 2))

        initialSession.userAnswer = "Room"
        initialSession.submitAnswer()
        initialSession.continueAfterFeedback()
        initialSession.userAnswer = "hey"

        let draftRestoredSession = ExtraStudyViewModel(
            repository: repository,
            sessionStore: sessionStore,
            clock: { now }
        )
        await draftRestoredSession.load(now: now)

        XCTAssertEqual(draftRestoredSession.selectedMode, .recentMistakes)
        XCTAssertEqual(draftRestoredSession.currentSubject?.id, vocabulary.id)
        XCTAssertEqual(draftRestoredSession.questionType, .reading)
        XCTAssertEqual(draftRestoredSession.userAnswer, "hey")
        XCTAssertEqual(draftRestoredSession.feedback, .none)
        XCTAssertEqual(draftRestoredSession.completedQuestionCount, 1)
        XCTAssertEqual(draftRestoredSession.completedSubjectCount, 0)
        XCTAssertEqual(draftRestoredSession.remainingCount, 2)
        XCTAssertEqual(draftRestoredSession.totalSubjectCount, 2)
        XCTAssertEqual(draftRestoredSession.totalQuestionCount, 3)
        XCTAssertEqual(draftRestoredSession.subjectProgressText, "Subjects: 0 of 2 complete")
        XCTAssertEqual(draftRestoredSession.questionProgressText, "Questions: 1 of 3 complete")
        XCTAssertEqual(draftRestoredSession.currentModeProgress(at: now), .recentMistakes(count: 2))

        draftRestoredSession.userAnswer = "heya"
        draftRestoredSession.submitAnswer()
        draftRestoredSession.continueAfterFeedback()
        draftRestoredSession.userAnswer = "Tree"
        draftRestoredSession.submitAnswer()

        let feedbackRestoredSession = ExtraStudyViewModel(
            repository: repository,
            sessionStore: sessionStore,
            clock: { now }
        )
        await feedbackRestoredSession.load(now: now)

        XCTAssertEqual(feedbackRestoredSession.currentSubject?.id, radical.id)
        XCTAssertEqual(feedbackRestoredSession.questionType, .meaning)
        XCTAssertEqual(feedbackRestoredSession.feedback, .incorrect(expected: "Person"))
        XCTAssertEqual(feedbackRestoredSession.completedQuestionCount, 2)
        XCTAssertEqual(feedbackRestoredSession.completedSubjectCount, 1)
        XCTAssertEqual(feedbackRestoredSession.remainingCount, 1)
        XCTAssertEqual(feedbackRestoredSession.totalSubjectCount, 2)
        XCTAssertEqual(feedbackRestoredSession.totalQuestionCount, 3)
        XCTAssertEqual(feedbackRestoredSession.subjectProgressText, "Subjects: 1 of 2 complete")
        XCTAssertEqual(feedbackRestoredSession.questionProgressText, "Questions: 2 of 3 complete")
        XCTAssertEqual(feedbackRestoredSession.currentModeProgress(at: now), .recentMistakes(count: 2))

        feedbackRestoredSession.continueAfterFeedback()
        feedbackRestoredSession.userAnswer = "Person"
        feedbackRestoredSession.submitAnswer()
        let saveCountBeforeCompletion = sessionStore.savedSessions.count
        feedbackRestoredSession.continueAfterFeedback()

        XCTAssertEqual(sessionStore.savedSessions.count, saveCountBeforeCompletion + 1)
        XCTAssertEqual(sessionStore.savedSessions.last?.phase, .completed)

        let completionRestoredSession = ExtraStudyViewModel(
            repository: repository,
            sessionStore: sessionStore,
            clock: { now }
        )
        await completionRestoredSession.load(now: now)

        XCTAssertFalse(completionRestoredSession.isStudying)
        XCTAssertEqual(completionRestoredSession.completedMode, .recentMistakes)
        XCTAssertEqual(completionRestoredSession.completedQuestionCount, 3)
        XCTAssertEqual(completionRestoredSession.completedSubjectCount, 2)
        XCTAssertEqual(completionRestoredSession.totalSubjectCount, 2)
        XCTAssertEqual(completionRestoredSession.totalQuestionCount, 3)
        XCTAssertEqual(completionRestoredSession.subjectProgressText, "Subjects: 2 of 2 complete")
        XCTAssertEqual(completionRestoredSession.questionProgressText, "Questions: 3 of 3 complete")
        XCTAssertEqual(
            completionRestoredSession.completionProgressText,
            "Completed 2 subjects and 3 questions"
        )
        XCTAssertEqual(
            completionRestoredSession.currentModeProgress(at: now),
            .recentMistakes(count: 2),
            "Recent Mistakes keeps the rolling source count distinct from whole-subject quiz progress."
        )
        XCTAssertFalse(
            sessionStore.savedSessions.contains { session in
                session.phase == .active && session.currentIndex >= session.queueSubjectIDs.count
            },
            "A compound transition must never persist an out-of-range active position"
        )

        await completionRestoredSession.returnToModes()
        XCTAssertEqual(sessionStore.session?.phase, .rollover)
        XCTAssertEqual(sessionStore.session?.modeRawValue, ExtraStudyMode.recentMistakes.rawValue)
        XCTAssertEqual(sessionStore.session?.queueSubjectIDs, [vocabulary.id, radical.id])
        XCTAssertFalse(completionRestoredSession.hasResumableSession)
        XCTAssertFalse(completionRestoredSession.isSessionPresented)
        XCTAssertEqual(repository.fetchCount, 5)
    }

    func test_extraStudyLoad_whenHistoryReadFails_retainsExactCurrentRecentMistakesSessionAndOffersRetry() async {
        let subject = SubjectSnapshot(
            id: 201,
            object: "vocabulary",
            characters: "部屋",
            slug: "部屋",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)]
        )
        let saved = ExtraStudySessionSnapshot(
            phase: .active,
            modeRawValue: ExtraStudyMode.recentMistakes.rawValue,
            queueSubjectIDs: [subject.id],
            queueSubjects: [ExtraStudySessionSubject(subject: subject)],
            currentIndex: 0,
            questionType: .reading,
            feedback: .none,
            userAnswer: "hey",
            completedQuestionCount: 1,
            completedSubjectCount: 0,
            pronunciationSelectionSeed: 47
        )
        let store = InMemoryExtraStudySessionStore(session: saved)
        let sut = ExtraStudyViewModel(
            repository: MockExtraStudyRepository(
                snapshot: .empty,
                fetchError: ExtraStudyReadError.persistenceUnavailable
            ),
            sessionStore: store
        )

        await sut.load(now: Date(timeIntervalSince1970: 1_723_046_400))

        XCTAssertEqual(
            sut.state,
            .failed("Extra Study history is unavailable on this device. Try again.")
        )
        XCTAssertEqual(
            sut.loadFailure,
            .other(message: "Extra Study history is unavailable on this device. Try again.")
        )
        XCTAssertEqual(sut.selectedMode, .recentMistakes)
        XCTAssertEqual(sut.currentSubject?.id, subject.id)
        XCTAssertEqual(sut.questionType, .reading)
        XCTAssertEqual(sut.userAnswer, "hey")
        XCTAssertEqual(sut.completedQuestionCount, 1)
        XCTAssertEqual(sut.pronunciationSelectionSeed, 47)
        XCTAssertTrue(sut.canRetryLoad(at: Date(timeIntervalSince1970: 1_723_046_401)))
        XCTAssertEqual(store.session, saved)
        XCTAssertTrue(store.savedSessions.isEmpty)
    }

    func test_extraStudyEndSession_cancelFromUnansweredQuestion_preservesRuntimeAndSnapshot() async throws {
        let subject = makeMeaningOnlyExtraStudySubject(id: 211, meaning: "Person")
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [subject],
                recentMistakes: [],
                burnedItems: []
            )
        )
        let store = InMemoryExtraStudySessionStore()
        let sut = ExtraStudyViewModel(repository: repository, sessionStore: store)

        await sut.load()
        sut.start(mode: .recentLessons)
        let snapshotBeforeConfirmation = try XCTUnwrap(store.session)
        let saveCountBeforeConfirmation = store.savedSessions.count

        sut.requestEndSession()

        XCTAssertEqual(
            sut.endSessionConfirmation,
            ExtraStudyViewModel.EndSessionConfirmation(
                mode: .recentLessons,
                phase: .active,
                remainingSubjectCount: 1
            )
        )
        XCTAssertEqual(store.session, snapshotBeforeConfirmation)

        sut.cancelEndSession()

        XCTAssertNil(sut.endSessionConfirmation)
        XCTAssertTrue(sut.isSessionPresented)
        XCTAssertTrue(sut.isStudying)
        XCTAssertEqual(sut.currentSubject?.id, subject.id)
        XCTAssertEqual(sut.feedback, .none)
        XCTAssertEqual(sut.userAnswer, "")
        XCTAssertEqual(store.session, snapshotBeforeConfirmation)
        XCTAssertEqual(store.savedSessions.count, saveCountBeforeConfirmation)
        XCTAssertEqual(repository.fetchCount, 1, "A local decision must not trigger transport work.")
        XCTAssertEqual(snapshotBeforeConfirmation.queueSubjects?.map(\.id), [subject.id])
    }

    func test_extraStudyEndSession_keepAndExitFromTypedDraft_preservesExactSnapshotAndRelaunchResume() async throws {
        let subject = makeMeaningOnlyExtraStudySubject(id: 212, meaning: "Power")
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [],
                recentMistakes: [subject],
                burnedItems: []
            )
        )
        let store = InMemoryExtraStudySessionStore()
        let sut = ExtraStudyViewModel(repository: repository, sessionStore: store)

        await sut.load()
        sut.start(mode: .recentMistakes)
        sut.userAnswer = "pow"
        let snapshotBeforeConfirmation = try XCTUnwrap(store.session)
        let saveCountBeforeConfirmation = store.savedSessions.count

        sut.requestEndSession()
        sut.keepAndExitSession()

        XCTAssertNil(sut.endSessionConfirmation)
        XCTAssertFalse(sut.isSessionPresented)
        XCTAssertTrue(sut.hasResumableSession)
        XCTAssertTrue(sut.isStudying, "Keep and Exit must not destroy the in-memory session.")
        XCTAssertEqual(sut.userAnswer, "pow")
        XCTAssertEqual(store.session, snapshotBeforeConfirmation)
        XCTAssertEqual(store.savedSessions.count, saveCountBeforeConfirmation)
        XCTAssertEqual(repository.fetchCount, 1, "A local decision must not trigger transport work.")
        XCTAssertEqual(snapshotBeforeConfirmation.queueSubjects?.map(\.id), [subject.id])

        let directNavigationResult = await sut.prepareForDirectNavigation(to: .burnedItems)
        XCTAssertEqual(directNavigationResult, .resumedExistingSession)
        XCTAssertTrue(sut.isSessionPresented)
        XCTAssertEqual(sut.selectedMode, .recentMistakes)
        XCTAssertEqual(sut.userAnswer, "pow")
        XCTAssertEqual(store.session, snapshotBeforeConfirmation)
        XCTAssertEqual(repository.fetchCount, 1, "Resuming an in-memory session must not refetch.")

        repository.snapshot = .empty
        let relaunched = ExtraStudyViewModel(repository: repository, sessionStore: store)
        await relaunched.load()

        XCTAssertEqual(relaunched.state, .loaded)
        XCTAssertTrue(relaunched.isSessionPresented)
        XCTAssertEqual(relaunched.selectedMode, .recentMistakes)
        XCTAssertEqual(relaunched.currentSubject, subject)
        XCTAssertEqual(relaunched.userAnswer, "pow")
        XCTAssertEqual(store.session, snapshotBeforeConfirmation)
        XCTAssertEqual(repository.fetchCount, 2)
    }

    func test_extraStudyEndSession_keepFromIncorrectFeedback_restoresTryAgainThenCancelAndDiscard() async throws {
        let subject = makeMeaningOnlyExtraStudySubject(id: 213, meaning: "Enter")
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [],
                recentMistakes: [],
                burnedItems: [subject]
            )
        )
        let store = InMemoryExtraStudySessionStore()
        let sut = ExtraStudyViewModel(repository: repository, sessionStore: store)

        await sut.load()
        sut.start(mode: .burnedItems)
        sut.userAnswer = "Leave"
        sut.submitAnswer()
        let snapshotBeforeConfirmation = try XCTUnwrap(store.session)

        XCTAssertEqual(sut.feedback, .incorrect(expected: "Enter"))
        sut.discardSession()
        XCTAssertEqual(store.session, snapshotBeforeConfirmation)
        XCTAssertEqual(sut.feedback, .incorrect(expected: "Enter"))

        sut.requestEndSession()
        XCTAssertEqual(store.session, snapshotBeforeConfirmation)
        sut.keepAndExitSession()

        let relaunched = ExtraStudyViewModel(repository: repository, sessionStore: store)
        await relaunched.load()

        XCTAssertEqual(relaunched.feedback, .incorrect(expected: "Enter"))
        XCTAssertEqual(relaunched.userAnswer, "Leave")
        XCTAssertEqual(relaunched.currentSubject, subject)
        XCTAssertEqual(store.session, snapshotBeforeConfirmation)

        relaunched.continueAfterFeedback()
        XCTAssertEqual(relaunched.feedback, .none)
        XCTAssertEqual(relaunched.userAnswer, "")
        let retrySnapshot = try XCTUnwrap(store.session)

        relaunched.requestEndSession()
        relaunched.cancelEndSession()
        XCTAssertTrue(relaunched.isSessionPresented)
        XCTAssertEqual(store.session, retrySnapshot)

        relaunched.requestEndSession()
        relaunched.discardSession()

        XCTAssertNil(relaunched.endSessionConfirmation)
        XCTAssertFalse(relaunched.isSessionPresented)
        XCTAssertFalse(relaunched.hasResumableSession)
        XCTAssertFalse(relaunched.isStudying)
        XCTAssertNil(relaunched.currentSubject)
        XCTAssertEqual(relaunched.feedback, .none)
        XCTAssertEqual(relaunched.userAnswer, "")
        XCTAssertNil(store.session)
        XCTAssertEqual(store.clearCount, 1)
        XCTAssertEqual(repository.fetchCount, 2, "Choices must not submit or add a repository fetch.")
    }

    func test_extraStudyEndSession_keepAndExit_restoresEmbeddedQueueWhenRelaunchFetchIsOffline() async throws {
        let subject = makeMeaningOnlyExtraStudySubject(id: 215, meaning: "River")
        let initialRepository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [subject],
                recentMistakes: [],
                burnedItems: []
            )
        )
        let store = InMemoryExtraStudySessionStore()
        let initial = ExtraStudyViewModel(repository: initialRepository, sessionStore: store)

        await initial.load()
        initial.start(mode: .recentLessons)
        initial.userAnswer = "riv"
        initial.requestEndSession()
        initial.keepAndExitSession()
        let keptSnapshot = try XCTUnwrap(store.session)

        let offlineRepository = MockExtraStudyRepository(
            snapshot: .empty,
            fetchError: ExtraStudyFixtureError.offline
        )
        let relaunched = ExtraStudyViewModel(repository: offlineRepository, sessionStore: store)
        await relaunched.load()

        XCTAssertEqual(relaunched.state, .failed("Offline fixture"))
        XCTAssertTrue(relaunched.isSessionPresented)
        XCTAssertEqual(relaunched.selectedMode, .recentLessons)
        XCTAssertEqual(relaunched.currentSubject, subject)
        XCTAssertEqual(relaunched.userAnswer, "riv")
        XCTAssertEqual(store.session, keptSnapshot)
        XCTAssertEqual(store.clearCount, 0)
        XCTAssertEqual(offlineRepository.fetchCount, 1)
    }

    func test_extraStudySession_legacyIDOnlySnapshotWhenOffline_isRetainedForLaterMigration() async {
        let legacySnapshot = ExtraStudySessionSnapshot(
            phase: .active,
            modeRawValue: ExtraStudyMode.recentLessons.rawValue,
            queueSubjectIDs: [216],
            currentIndex: 0,
            questionType: .meaning,
            feedback: .none,
            userAnswer: "legacy draft",
            completedQuestionCount: 0,
            completedSubjectCount: 0
        )
        let store = InMemoryExtraStudySessionStore(session: legacySnapshot)
        let repository = MockExtraStudyRepository(
            snapshot: .empty,
            fetchError: ExtraStudyFixtureError.offline
        )
        let sut = ExtraStudyViewModel(repository: repository, sessionStore: store)

        await sut.load()

        XCTAssertEqual(sut.state, .failed("Offline fixture"))
        XCTAssertFalse(sut.hasResumableSession)
        XCTAssertEqual(
            sut.protectedLegacySession,
            ExtraStudyViewModel.ProtectedLegacySession(mode: .recentLessons, itemCount: 1)
        )
        XCTAssertEqual(store.session, legacySnapshot)
        XCTAssertEqual(store.clearCount, 0)
    }

    func test_extraStudySession_pickerStartWithUnresolvedLegacyQueue_requiresExplicitDiscard() async {
        let availableSubject = makeMeaningOnlyExtraStudySubject(id: 219, meaning: "Available")
        let legacySnapshot = ExtraStudySessionSnapshot(
            phase: .active,
            modeRawValue: ExtraStudyMode.recentMistakes.rawValue,
            queueSubjectIDs: [217],
            currentIndex: 0,
            questionType: .meaning,
            feedback: .none,
            userAnswer: "aged-out draft",
            completedQuestionCount: 0,
            completedSubjectCount: 0
        )
        let store = InMemoryExtraStudySessionStore(session: legacySnapshot)
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [availableSubject],
                recentMistakes: [],
                burnedItems: []
            )
        )
        let sut = ExtraStudyViewModel(repository: repository, sessionStore: store)

        await sut.load()

        XCTAssertEqual(sut.state, .loaded)
        XCTAssertFalse(sut.hasResumableSession)
        XCTAssertEqual(
            sut.protectedLegacySession,
            ExtraStudyViewModel.ProtectedLegacySession(mode: .recentMistakes, itemCount: 1)
        )
        XCTAssertEqual(store.session, legacySnapshot)
        XCTAssertTrue(store.savedSessions.isEmpty)
        XCTAssertEqual(store.clearCount, 0)

        sut.start(mode: .recentLessons)

        XCTAssertTrue(sut.isProtectedLegacyDiscardConfirmationPresented)
        XCTAssertFalse(sut.isStudying)
        XCTAssertEqual(store.session, legacySnapshot)
        XCTAssertTrue(store.savedSessions.isEmpty)
        XCTAssertEqual(store.clearCount, 0)

        sut.cancelDiscardProtectedLegacySession()
        sut.discardProtectedLegacySession()
        XCTAssertEqual(store.session, legacySnapshot, "Discard must require a current confirmation.")

        sut.requestDiscardProtectedLegacySession()
        sut.discardProtectedLegacySession()
        XCTAssertFalse(sut.hasProtectedLegacySession)
        XCTAssertNil(store.session)
        XCTAssertEqual(store.clearCount, 1)

        sut.start(mode: .recentLessons)
        XCTAssertEqual(sut.currentSubject, availableSubject)
        XCTAssertEqual(store.session?.queueSubjectIDs, [availableSubject.id])
    }

    func test_prepareForDirectNavigation_withUnresolvedLegacyQueue_preservesProtectedSnapshot() async {
        let availableSubject = makeMeaningOnlyExtraStudySubject(id: 220, meaning: "Available")
        let legacySnapshot = ExtraStudySessionSnapshot(
            phase: .active,
            modeRawValue: ExtraStudyMode.recentMistakes.rawValue,
            queueSubjectIDs: [221],
            currentIndex: 0,
            questionType: .meaning,
            feedback: .none,
            userAnswer: "protected draft",
            completedQuestionCount: 0,
            completedSubjectCount: 0
        )
        let store = InMemoryExtraStudySessionStore(session: legacySnapshot)
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [availableSubject],
                recentMistakes: [],
                burnedItems: []
            )
        )
        let sut = ExtraStudyViewModel(repository: repository, sessionStore: store)

        let result = await sut.prepareForDirectNavigation(to: .recentLessons)

        XCTAssertEqual(result, .unavailable)
        XCTAssertEqual(
            sut.protectedLegacySession,
            ExtraStudyViewModel.ProtectedLegacySession(mode: .recentMistakes, itemCount: 1)
        )
        XCTAssertFalse(sut.isStudying)
        XCTAssertEqual(store.session, legacySnapshot)
        XCTAssertTrue(store.savedSessions.isEmpty)
        XCTAssertEqual(store.clearCount, 0)
        XCTAssertEqual(repository.fetchCount, 1)
    }

    func test_extraStudySession_resolvedLegacyQueue_isEmbeddedBeforeSubsequentOfflineRelaunch() async throws {
        let subject = makeMeaningOnlyExtraStudySubject(id: 218, meaning: "Village")
        let legacySnapshot = ExtraStudySessionSnapshot(
            phase: .active,
            modeRawValue: ExtraStudyMode.recentMistakes.rawValue,
            queueSubjectIDs: [subject.id],
            currentIndex: 0,
            questionType: .meaning,
            feedback: .none,
            userAnswer: "vill",
            completedQuestionCount: 0,
            completedSubjectCount: 0
        )
        let store = InMemoryExtraStudySessionStore(session: legacySnapshot)
        let resolvingRepository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [],
                recentMistakes: [subject],
                burnedItems: []
            )
        )
        let resolved = ExtraStudyViewModel(repository: resolvingRepository, sessionStore: store)

        await resolved.load()

        XCTAssertEqual(resolved.currentSubject, subject)
        XCTAssertEqual(resolved.userAnswer, "vill")
        XCTAssertFalse(resolved.hasProtectedLegacySession)
        XCTAssertEqual(store.savedSessions.count, 1)
        let migratedSnapshot = try XCTUnwrap(store.session)
        XCTAssertEqual(migratedSnapshot.queueSubjects?.map(\.id), [subject.id])
        XCTAssertEqual(migratedSnapshot.userAnswer, legacySnapshot.userAnswer)
        XCTAssertEqual(store.clearCount, 0)

        let offlineRepository = MockExtraStudyRepository(
            snapshot: .empty,
            fetchError: ExtraStudyFixtureError.offline
        )
        let offlineRelaunch = ExtraStudyViewModel(repository: offlineRepository, sessionStore: store)
        await offlineRelaunch.load()

        XCTAssertEqual(offlineRelaunch.state, .failed("Offline fixture"))
        XCTAssertTrue(offlineRelaunch.isSessionPresented)
        XCTAssertEqual(offlineRelaunch.currentSubject, subject)
        XCTAssertEqual(offlineRelaunch.userAnswer, "vill")
        XCTAssertEqual(store.session, migratedSnapshot)
        XCTAssertEqual(store.savedSessions.count, 1)
        XCTAssertEqual(store.clearCount, 0)
    }

    func test_extraStudyEndSession_completedButUndismissed_supportsCancelKeepResumeAndDiscard() async throws {
        let subject = makeMeaningOnlyExtraStudySubject(id: 214, meaning: "One")
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [subject],
                recentMistakes: [],
                burnedItems: []
            )
        )
        let store = InMemoryExtraStudySessionStore()
        let sut = ExtraStudyViewModel(repository: repository, sessionStore: store)

        await sut.load()
        sut.start(mode: .recentLessons)
        completeMeaningOnlyQueue(sut)
        let completedSnapshot = try XCTUnwrap(store.session)
        let completedSaveCount = store.savedSessions.count

        sut.requestEndSession()
        XCTAssertEqual(
            sut.endSessionConfirmation,
            ExtraStudyViewModel.EndSessionConfirmation(
                mode: .recentLessons,
                phase: .completed,
                remainingSubjectCount: 0
            )
        )
        sut.cancelEndSession()
        XCTAssertTrue(sut.isSessionPresented)
        XCTAssertEqual(store.session, completedSnapshot)

        sut.requestEndSession()
        sut.keepAndExitSession()
        XCTAssertFalse(sut.isSessionPresented)
        XCTAssertTrue(sut.hasResumableSession)
        XCTAssertEqual(store.session, completedSnapshot)
        XCTAssertEqual(store.savedSessions.count, completedSaveCount)

        let relaunched = ExtraStudyViewModel(repository: repository, sessionStore: store)
        await relaunched.load()
        XCTAssertTrue(relaunched.isSessionPresented)
        XCTAssertEqual(relaunched.completedMode, .recentLessons)
        XCTAssertEqual(relaunched.completedSubjectCount, 1)
        XCTAssertEqual(store.session, completedSnapshot)

        relaunched.requestEndSession()
        relaunched.discardSession()
        XCTAssertFalse(relaunched.hasResumableSession)
        XCTAssertNil(relaunched.completedMode)
        XCTAssertNil(store.session)
        XCTAssertEqual(repository.fetchCount, 2)
    }

    func test_extraStudyLoad_withoutExplicitDate_reusesFirstInjectedClockSampleForQueueAndFreshness() async {
        let firstClockSample = Date(timeIntervalSince1970: 1_725_100_000)
        let laterClockSample = firstClockSample.addingTimeInterval(60)
        var currentClockSample = firstClockSample
        let repository = MockExtraStudyRepository(snapshot: .empty)
        let sut = ExtraStudyViewModel(
            repository: repository,
            clock: {
                defer { currentClockSample = laterClockSample }
                return currentClockSample
            }
        )

        await sut.load()

        XCTAssertEqual(repository.fetchedDates.first, firstClockSample)
        XCTAssertEqual(sut.recentMistakesObservedAt, firstClockSample)
    }

    func test_extraStudyDirectNavigation_withoutExplicitDate_usesInjectedClockForQueueConstruction() async {
        let injectedNow = Date(timeIntervalSince1970: 1_725_200_000)
        let subject = makeMeaningOnlyExtraStudySubject(id: 300, meaning: "Direct")
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [],
                recentMistakes: [],
                burnedItems: [subject]
            )
        )
        let sut = ExtraStudyViewModel(
            repository: repository,
            clock: { injectedNow }
        )

        let result = await sut.prepareForDirectNavigation(to: .burnedItems)

        XCTAssertEqual(result, .startedRequestedMode)
        XCTAssertEqual(repository.fetchedDates, [injectedNow])
    }

    func test_extraStudyReturnToModes_withoutExplicitDate_usesCurrentInjectedClockForRefresh() async {
        var injectedNow = Date(timeIntervalSince1970: 1_725_300_000)
        let subject = makeMeaningOnlyExtraStudySubject(id: 300, meaning: "Complete")
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [subject],
                recentMistakes: [],
                burnedItems: []
            )
        )
        let sut = ExtraStudyViewModel(
            repository: repository,
            clock: { injectedNow }
        )
        await sut.load()
        sut.start(mode: .recentLessons)
        sut.userAnswer = "Complete"
        sut.submitAnswer()
        sut.continueAfterFeedback()
        injectedNow = injectedNow.addingTimeInterval(60)

        await sut.returnToModes()

        XCTAssertEqual(repository.fetchedDates.last, injectedNow)
        XCTAssertEqual(repository.fetchedDates.count, 2)
    }

    func test_returnToModes_afterCompletion_refreshesAvailabilityBeforeRepeatedSession() async {
        let completedSubject = SubjectSnapshot(
            id: 301,
            object: "radical",
            characters: "入",
            slug: "enter",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Enter", primary: true, acceptedAnswer: true)],
            readings: []
        )
        let refreshedSubject = SubjectSnapshot(
            id: 302,
            object: "radical",
            characters: "力",
            slug: "power",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Power", primary: true, acceptedAnswer: true)],
            readings: []
        )
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [completedSubject],
                recentMistakes: [],
                burnedItems: []
            )
        )
        let store = InMemoryExtraStudySessionStore()
        let sut = ExtraStudyViewModel(repository: repository, sessionStore: store)

        await sut.load()
        sut.start(mode: .recentLessons)
        sut.userAnswer = "Enter"
        sut.submitAnswer()
        sut.continueAfterFeedback()

        XCTAssertEqual(sut.completedMode, .recentLessons)
        XCTAssertEqual(store.session?.phase, .completed)

        repository.snapshot = ExtraStudySnapshot(
            recentLessons: [refreshedSubject],
            recentMistakes: [],
            burnedItems: []
        )
        let refreshDate = Date(timeIntervalSince1970: 1_725_000_000)
        await sut.returnToModes(now: refreshDate)

        XCTAssertEqual(repository.fetchCount, 2)
        XCTAssertEqual(repository.fetchedDates.last, refreshDate)
        XCTAssertEqual(sut.state, .loaded)
        XCTAssertNil(sut.completedMode)
        if let rollover = store.session,
           case let .restored(mode, queue, pending) = rollover.validatedRestoration(legacyCatalog: nil) {
            XCTAssertEqual(rollover.phase, .rollover)
            XCTAssertEqual(mode, .recentLessons)
            XCTAssertEqual(queue.map(\.id), [completedSubject.id])
            XCTAssertEqual(pending[.recentLessons], [completedSubject.id])
        } else {
            XCTFail("Expected valid rollover history for the completed queue.")
        }
        XCTAssertFalse(sut.hasResumableSession)
        XCTAssertFalse(sut.isSessionPresented)
        XCTAssertEqual(sut.count(for: .recentLessons), 1)

        sut.start(mode: .recentLessons)

        XCTAssertEqual(sut.currentSubject?.id, refreshedSubject.id)
        XCTAssertNotEqual(sut.currentSubject?.id, completedSubject.id)

        await sut.returnToModes()
        XCTAssertEqual(repository.fetchCount, 2, "Completion dismissal must be single-flight.")
    }

    func test_extraStudySession_completedRollover_usesInjectedPermutationWithoutChangingInitialOrder() async {
        let subjects = [
            makeMeaningOnlyExtraStudySubject(id: 401, meaning: "One"),
            makeMeaningOnlyExtraStudySubject(id: 402, meaning: "Two"),
            makeMeaningOnlyExtraStudySubject(id: 403, meaning: "Three")
        ]
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: subjects,
                recentMistakes: [],
                burnedItems: []
            )
        )
        let randomizer = RecordingExtraStudyQueueRandomizer { subjects, _ in
            Array(subjects.reversed())
        }
        let store = InMemoryExtraStudySessionStore()
        let sut = ExtraStudyViewModel(
            repository: repository,
            sessionStore: store,
            rolloverRandomizer: randomizer
        )

        await sut.load()
        sut.start(mode: .recentLessons)

        XCTAssertEqual(sut.currentSubject?.id, 401, "A first session must keep repository order.")
        XCTAssertEqual(randomizer.callCount, 0)
        completeMeaningOnlyQueue(sut)
        XCTAssertEqual(store.session?.queueSubjectIDs, [401, 402, 403])

        await sut.returnToModes()

        XCTAssertEqual(
            store.session?.phase,
            .rollover,
            "Dismissing completion must retain only the non-resumable rollover intent."
        )
        sut.start(mode: .recentLessons)
        XCTAssertEqual(randomizer.callCount, 1)
        XCTAssertEqual(sut.currentSubject?.id, 403)
        XCTAssertEqual(store.session?.queueSubjectIDs, [403, 402, 401])
        XCTAssertEqual(sut.completedQuestionCount, 0)
        XCTAssertEqual(sut.completedSubjectCount, 0)
    }

    func test_extraStudySession_rolloverAfterRelaunch_avoidsCompletedPermutation() async {
        let subjects = [
            makeMeaningOnlyExtraStudySubject(id: 431, meaning: "One"),
            makeMeaningOnlyExtraStudySubject(id: 432, meaning: "Two"),
            makeMeaningOnlyExtraStudySubject(id: 433, meaning: "Three")
        ]
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: subjects,
                recentMistakes: [],
                burnedItems: []
            )
        )
        let randomizer = RecordingExtraStudyQueueRandomizer { subjects, _ in subjects }
        let store = InMemoryExtraStudySessionStore()
        let first = ExtraStudyViewModel(
            repository: repository,
            sessionStore: store,
            rolloverRandomizer: randomizer
        )

        await first.load()
        first.start(mode: .recentLessons)
        completeMeaningOnlyQueue(first)
        await first.returnToModes()

        XCTAssertEqual(store.session?.phase, .rollover)
        XCTAssertEqual(store.session?.queueSubjectIDs, [431, 432, 433])

        let relaunched = ExtraStudyViewModel(
            repository: repository,
            sessionStore: store,
            rolloverRandomizer: randomizer
        )
        await relaunched.load()

        XCTAssertFalse(relaunched.hasResumableSession)
        XCTAssertFalse(relaunched.isSessionPresented)
        XCTAssertEqual(store.session?.phase, .rollover)

        relaunched.start(mode: .recentLessons)

        XCTAssertEqual(randomizer.callCount, 1)
        XCTAssertEqual(store.session?.phase, .active)
        XCTAssertEqual(store.session?.queueSubjectIDs, [432, 433, 431])
        XCTAssertEqual(relaunched.currentSubject?.id, 432)
        XCTAssertEqual(relaunched.completedQuestionCount, 0)
        XCTAssertEqual(relaunched.completedSubjectCount, 0)
    }

    func test_extraStudySession_repeatedRollover_neverImmediatelyReusesCompletedPermutation() async {
        let subjects = [
            makeMeaningOnlyExtraStudySubject(id: 411, meaning: "One"),
            makeMeaningOnlyExtraStudySubject(id: 412, meaning: "Two"),
            makeMeaningOnlyExtraStudySubject(id: 413, meaning: "Three")
        ]
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [],
                recentMistakes: subjects,
                burnedItems: []
            )
        )
        let randomizer = RecordingExtraStudyQueueRandomizer { subjects, _ in
            Array(subjects.reversed())
        }
        let store = InMemoryExtraStudySessionStore()
        let sut = ExtraStudyViewModel(
            repository: repository,
            sessionStore: store,
            rolloverRandomizer: randomizer
        )

        await sut.load()
        sut.start(mode: .recentMistakes)
        completeMeaningOnlyQueue(sut)
        await sut.returnToModes()
        sut.start(mode: .recentMistakes)
        XCTAssertEqual(store.session?.queueSubjectIDs, [413, 412, 411])

        completeMeaningOnlyQueue(sut)
        await sut.returnToModes()
        sut.start(mode: .recentMistakes)

        XCTAssertEqual(randomizer.callCount, 2)
        XCTAssertEqual(store.session?.queueSubjectIDs, [412, 411, 413])
        XCTAssertNotEqual(store.session?.queueSubjectIDs, [413, 412, 411])
    }

    func test_extraStudySession_rolloverWithOneOrZeroSubjects_isSafeAndSkipsRandomizer() async {
        let onlySubject = makeMeaningOnlyExtraStudySubject(id: 421, meaning: "Only")
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [],
                recentMistakes: [],
                burnedItems: [onlySubject]
            )
        )
        let randomizer = RecordingExtraStudyQueueRandomizer { subjects, _ in
            XCTFail("A one-item or empty queue does not need permutation.")
            return subjects
        }
        let sut = ExtraStudyViewModel(
            repository: repository,
            rolloverRandomizer: randomizer
        )

        await sut.load()
        sut.start(mode: .burnedItems)
        completeMeaningOnlyQueue(sut)
        await sut.returnToModes()
        sut.start(mode: .burnedItems)

        XCTAssertEqual(sut.currentSubject?.id, onlySubject.id)
        XCTAssertEqual(randomizer.callCount, 0)
        completeMeaningOnlyQueue(sut)

        repository.snapshot = .empty
        await sut.returnToModes()
        sut.start(mode: .burnedItems)

        XCTAssertFalse(sut.isStudying)
        XCTAssertNil(sut.currentSubject)
        XCTAssertEqual(randomizer.callCount, 0)
    }

    func test_prepareForDirectNavigation_whenSessionExists_resumesWithoutResettingProgress() async {
        let subject = SubjectSnapshot(
            id: 201,
            object: "vocabulary",
            characters: "部屋",
            slug: "部屋",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)]
        )
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [],
                recentMistakes: [subject],
                burnedItems: []
            )
        )
        let store = InMemoryExtraStudySessionStore()
        let initialSession = ExtraStudyViewModel(repository: repository, sessionStore: store)
        await initialSession.load()
        initialSession.start(mode: .recentMistakes)
        initialSession.userAnswer = "remembered draft"

        let existingResult = await initialSession.prepareForDirectNavigation(to: .burnedItems)
        XCTAssertEqual(existingResult, .resumedExistingSession)
        XCTAssertEqual(initialSession.selectedMode, .recentMistakes)
        XCTAssertEqual(initialSession.userAnswer, "remembered draft")
        XCTAssertEqual(repository.fetchCount, 1)

        let relaunchedSession = ExtraStudyViewModel(repository: repository, sessionStore: store)
        let relaunchedResult = await relaunchedSession.prepareForDirectNavigation(to: .burnedItems)
        XCTAssertEqual(relaunchedResult, .resumedExistingSession)
        XCTAssertEqual(relaunchedSession.selectedMode, .recentMistakes)
        XCTAssertEqual(relaunchedSession.userAnswer, "remembered draft")
        XCTAssertEqual(repository.fetchCount, 2)
    }

    private func makeMeaningOnlyExtraStudySubject(id: Int, meaning: String) -> SubjectSnapshot {
        SubjectSnapshot(
            id: id,
            object: "radical",
            characters: meaning,
            slug: meaning.lowercased(),
            level: 1,
            meanings: [MeaningSnapshot(meaning: meaning, primary: true, acceptedAnswer: true)],
            readings: []
        )
    }

    private func completeMeaningOnlyQueue(_ sut: ExtraStudyViewModel) {
        let expectedSubjectCount = sut.remainingCount
        for _ in 0..<expectedSubjectCount {
            guard let subject = sut.currentSubject else {
                XCTFail("The queue ended before every eligible subject was completed.")
                return
            }
            sut.userAnswer = subject.primaryMeaning ?? ""
            sut.submitAnswer()
            XCTAssertEqual(sut.feedback, .correct)
            guard sut.feedback == .correct else { return }
            sut.continueAfterFeedback()
        }
        XCTAssertFalse(sut.isStudying)
    }

    func test_prepareForDirectNavigation_whenLoadedCountsAreStale_refreshesBeforeStarting() async {
        let subject = SubjectSnapshot(
            id: 201,
            object: "vocabulary",
            characters: "部屋",
            slug: "部屋",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)]
        )
        let repository = MockExtraStudyRepository(snapshot: .empty)
        let sut = ExtraStudyViewModel(repository: repository)
        await sut.load()
        repository.snapshot = ExtraStudySnapshot(
            recentLessons: [],
            recentMistakes: [subject],
            burnedItems: []
        )

        let result = await sut.prepareForDirectNavigation(to: .recentMistakes)
        XCTAssertEqual(result, .startedRequestedMode)
        XCTAssertEqual(repository.fetchCount, 2)
        XCTAssertEqual(sut.selectedMode, .recentMistakes)
        XCTAssertEqual(sut.currentSubject?.id, subject.id)
    }

    func test_prepareForDirectNavigation_whenQueueBecameEmpty_returnsUnavailableLoadedState() async {
        let subject = SubjectSnapshot(
            id: 201,
            object: "vocabulary",
            characters: "部屋",
            slug: "部屋",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)]
        )
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [],
                recentMistakes: [subject],
                burnedItems: []
            )
        )
        let sut = ExtraStudyViewModel(repository: repository)
        await sut.load()
        repository.snapshot = .empty

        let result = await sut.prepareForDirectNavigation(to: .recentMistakes)

        XCTAssertEqual(result, .unavailable)
        XCTAssertEqual(sut.state, .loaded)
        XCTAssertEqual(sut.count(for: .recentMistakes), 0)
        XCTAssertFalse(sut.isStudying)
    }

    func test_extraStudySession_corruptOrStaleSnapshots_areClearedWithoutPartialRestoration() async {
        let vocabulary = SubjectSnapshot(
            id: 201,
            object: "vocabulary",
            characters: "部屋",
            slug: "部屋",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)]
        )
        let radical = SubjectSnapshot(
            id: 202,
            object: "radical",
            characters: "人",
            slug: "person",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Person", primary: true, acceptedAnswer: true)],
            readings: []
        )
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [],
                recentMistakes: [vocabulary, radical],
                burnedItems: []
            )
        )
        let corruptSnapshots: [(name: String, snapshot: ExtraStudySessionSnapshot)] = [
            (
                "unknown mode",
                ExtraStudySessionSnapshot(
                    phase: .active,
                    modeRawValue: "future-mode",
                    queueSubjectIDs: [201, 202],
                    currentIndex: 0,
                    questionType: .meaning,
                    feedback: .none,
                    userAnswer: "",
                    completedQuestionCount: 0,
                    completedSubjectCount: 0
                )
            ),
            (
                "duplicate queue IDs",
                ExtraStudySessionSnapshot(
                    phase: .active,
                    modeRawValue: ExtraStudyMode.recentMistakes.rawValue,
                    queueSubjectIDs: [201, 201],
                    currentIndex: 0,
                    questionType: .meaning,
                    feedback: .none,
                    userAnswer: "",
                    completedQuestionCount: 0,
                    completedSubjectCount: 0
                )
            ),
            (
                "impossible active counters",
                ExtraStudySessionSnapshot(
                    phase: .active,
                    modeRawValue: ExtraStudyMode.recentMistakes.rawValue,
                    queueSubjectIDs: [201, 202],
                    currentIndex: 0,
                    questionType: .meaning,
                    feedback: .none,
                    userAnswer: "",
                    completedQuestionCount: 1,
                    completedSubjectCount: 1
                )
            ),
            (
                "reading prompt for no-reading subject",
                ExtraStudySessionSnapshot(
                    phase: .active,
                    modeRawValue: ExtraStudyMode.recentMistakes.rawValue,
                    queueSubjectIDs: [202],
                    currentIndex: 0,
                    questionType: .reading,
                    feedback: .none,
                    userAnswer: "ひと",
                    completedQuestionCount: 1,
                    completedSubjectCount: 0
                )
            ),
            (
                "invalid completed index",
                ExtraStudySessionSnapshot(
                    phase: .completed,
                    modeRawValue: ExtraStudyMode.recentMistakes.rawValue,
                    queueSubjectIDs: [201, 202],
                    currentIndex: 1,
                    questionType: .meaning,
                    feedback: .none,
                    userAnswer: "",
                    completedQuestionCount: 3,
                    completedSubjectCount: 2
                )
            ),
            (
                "invalid completed counters",
                ExtraStudySessionSnapshot(
                    phase: .completed,
                    modeRawValue: ExtraStudyMode.recentMistakes.rawValue,
                    queueSubjectIDs: [201, 202],
                    currentIndex: 2,
                    questionType: .meaning,
                    feedback: .none,
                    userAnswer: "",
                    completedQuestionCount: 2,
                    completedSubjectCount: 1
                )
            )
        ]

        for corruptCase in corruptSnapshots {
            let sessionStore = InMemoryExtraStudySessionStore(session: corruptCase.snapshot)
            let sut = ExtraStudyViewModel(repository: repository, sessionStore: sessionStore)

            await sut.load()

            XCTAssertEqual(sut.state, .loaded, corruptCase.name)
            XCTAssertNil(sut.selectedMode, corruptCase.name)
            XCTAssertNil(sut.completedMode, corruptCase.name)
            XCTAssertNil(sut.currentSubject, corruptCase.name)
            XCTAssertEqual(sut.currentIndex, 0, corruptCase.name)
            XCTAssertEqual(sut.completedQuestionCount, 0, corruptCase.name)
            XCTAssertEqual(sut.completedSubjectCount, 0, corruptCase.name)
            XCTAssertNil(sessionStore.session, corruptCase.name)
            XCTAssertEqual(sessionStore.clearCount, 1, corruptCase.name)
        }
    }

    func test_userDefaultsExtraStudySessionStore_roundTripsAndFailsClosedForUnsupportedData() throws {
        let suiteName = "ExtraStudySessionStoreTests.\(UUID().uuidString)"
        let key = "session"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let subjects = [
            makeMeaningOnlyExtraStudySubject(id: 201, meaning: "Room"),
            makeMeaningOnlyExtraStudySubject(id: 202, meaning: "Person")
        ]
        let snapshot = ExtraStudySessionSnapshot(
            phase: .active,
            modeRawValue: ExtraStudyMode.recentMistakes.rawValue,
            queueSubjectIDs: [201, 202],
            queueSubjects: subjects.map { ExtraStudySessionSubject(subject: $0) },
            currentIndex: 0,
            questionType: .meaning,
            feedback: .none,
            userAnswer: "room",
            completedQuestionCount: 0,
            completedSubjectCount: 0
        )
        let store = UserDefaultsExtraStudySessionStore(defaults: defaults, key: key)

        store.saveSession(snapshot)

        XCTAssertEqual(
            UserDefaultsExtraStudySessionStore(defaults: defaults, key: key).loadSession(),
            snapshot
        )

        let savedData = try XCTUnwrap(defaults.data(forKey: key))
        var envelope = try XCTUnwrap(
            JSONSerialization.jsonObject(with: savedData) as? [String: Any]
        )

        var legacySnapshotObject = try XCTUnwrap(envelope["snapshot"] as? [String: Any])
        var legacyQueueSubjects = try XCTUnwrap(legacySnapshotObject["queueSubjects"] as? [[String: Any]])
        for index in legacyQueueSubjects.indices {
            legacyQueueSubjects[index].removeValue(forKey: "auxiliaryMeanings")
            legacyQueueSubjects[index].removeValue(forKey: "partsOfSpeech")
        }
        legacySnapshotObject["queueSubjects"] = legacyQueueSubjects
        envelope["snapshot"] = legacySnapshotObject
        defaults.set(try JSONSerialization.data(withJSONObject: envelope), forKey: key)

        let decodedPreSemanticsSnapshot = try XCTUnwrap(store.loadSession())
        XCTAssertEqual(decodedPreSemanticsSnapshot.queueSubjects?.first?.auxiliaryMeanings, nil)
        XCTAssertEqual(decodedPreSemanticsSnapshot.queueSubjects?.first?.partsOfSpeech, nil)

        legacySnapshotObject.removeValue(forKey: "queueSubjects")
        envelope["snapshot"] = legacySnapshotObject
        defaults.set(try JSONSerialization.data(withJSONObject: envelope), forKey: key)
        XCTAssertEqual(
            store.loadSession(),
            ExtraStudySessionSnapshot(
                phase: .active,
                modeRawValue: ExtraStudyMode.recentMistakes.rawValue,
                queueSubjectIDs: [201, 202],
                currentIndex: 0,
                questionType: .meaning,
                feedback: .none,
                userAnswer: "room",
                completedQuestionCount: 0,
                completedSubjectCount: 0
            ),
            "Version-1 ID-only snapshots must remain decodable after embedded queues are introduced."
        )

        var unsupportedEnvelope = envelope
        unsupportedEnvelope["version"] = 999
        defaults.set(
            try JSONSerialization.data(withJSONObject: unsupportedEnvelope),
            forKey: key
        )
        XCTAssertEqual(store.loadSessionState(), .corrupt)
        XCTAssertNil(defaults.data(forKey: key))
        XCTAssertNotNil(
            defaults.data(forKey: UserDefaultsExtraStudySessionStore.quarantineKey(for: key))
        )
    }

    func test_userDefaultsExtraStudySessionStore_writeFailsOnce_preservesLastGoodSnapshotUntilExplicitRetry() throws {
        let suiteName = "ExtraStudySessionWriteFailureTests.\(UUID().uuidString)"
        let key = "session"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let subject = makeMeaningOnlyExtraStudySubject(id: 210, meaning: "Room")
        let durable = ExtraStudySessionSnapshot(
            phase: .active,
            modeRawValue: ExtraStudyMode.recentLessons.rawValue,
            queueSubjectIDs: [subject.id],
            queueSubjects: [ExtraStudySessionSubject(subject: subject)],
            currentIndex: 0,
            questionType: .meaning,
            feedback: .none,
            userAnswer: "old",
            completedQuestionCount: 0,
            completedSubjectCount: 0
        )
        let newest = ExtraStudySessionSnapshot(
            phase: .active,
            modeRawValue: ExtraStudyMode.recentLessons.rawValue,
            queueSubjectIDs: [subject.id],
            queueSubjects: [ExtraStudySessionSubject(subject: subject)],
            currentIndex: 0,
            questionType: .meaning,
            feedback: .none,
            userAnswer: "newest",
            completedQuestionCount: 0,
            completedSubjectCount: 0
        )
        UserDefaultsExtraStudySessionStore(defaults: defaults, key: key).saveSession(durable)
        let durableData = try XCTUnwrap(defaults.data(forKey: key))
        let failing = UserDefaultsExtraStudySessionStore(
            defaults: defaults,
            key: key,
            script: .writeFailsOnce
        )

        XCTAssertEqual(failing.saveSessionState(newest), .failed)
        XCTAssertEqual(defaults.data(forKey: key), durableData)
        XCTAssertEqual(failing.loadSessionState(), .writeFailed(newest))

        let reconstructed = UserDefaultsExtraStudySessionStore(
            defaults: defaults,
            key: key,
            script: .writeFailsOnce
        )
        XCTAssertEqual(reconstructed.saveSessionState(newest), .saved)
        XCTAssertEqual(reconstructed.loadSession(), newest)
    }

    func test_userDefaultsExtraStudySessionStore_corruptData_isQuarantinedAndBlocksWritesUntilReset() throws {
        let suiteName = "ExtraStudySessionCorruptionTests.\(UUID().uuidString)"
        let key = "session"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let corruptData = Data([0xFF, 0x00])
        defaults.set(corruptData, forKey: key)

        let first = UserDefaultsExtraStudySessionStore(defaults: defaults, key: key)
        XCTAssertEqual(first.loadSessionState(), .corrupt)
        XCTAssertNil(defaults.data(forKey: key))
        XCTAssertEqual(
            defaults.data(forKey: UserDefaultsExtraStudySessionStore.quarantineKey(for: key)),
            corruptData
        )

        let subject = makeMeaningOnlyExtraStudySubject(id: 211, meaning: "Person")
        let replacement = ExtraStudySessionSnapshot(
            phase: .active,
            modeRawValue: ExtraStudyMode.recentLessons.rawValue,
            queueSubjectIDs: [subject.id],
            queueSubjects: [ExtraStudySessionSubject(subject: subject)],
            currentIndex: 0,
            questionType: .meaning,
            feedback: .none,
            userAnswer: "",
            completedQuestionCount: 0,
            completedSubjectCount: 0
        )
        let reconstructed = UserDefaultsExtraStudySessionStore(defaults: defaults, key: key)
        XCTAssertEqual(reconstructed.loadSessionState(), .corrupt)
        XCTAssertEqual(reconstructed.saveSessionState(replacement), .blockedByCorruption)
        XCTAssertEqual(
            defaults.data(forKey: UserDefaultsExtraStudySessionStore.quarantineKey(for: key)),
            corruptData
        )

        reconstructed.resetQuarantinedSession()
        XCTAssertEqual(reconstructed.loadSessionState(), .empty)
        XCTAssertEqual(reconstructed.saveSessionState(replacement), .saved)
        XCTAssertEqual(reconstructed.loadSession(), replacement)
    }

    func test_extraStudySession_writeFailure_blocksProgressAndRetriesNewestSnapshot() async throws {
        let subject = makeMeaningOnlyExtraStudySubject(id: 212, meaning: "Tree")
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [subject],
                recentMistakes: [],
                burnedItems: []
            )
        )
        let suiteName = "ExtraStudySessionViewModelWriteFailureTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = UserDefaultsExtraStudySessionStore(
            defaults: defaults,
            key: "session",
            script: .writeFailsOnce
        )
        let sut = ExtraStudyViewModel(repository: repository, sessionStore: store)

        await sut.load()
        sut.start(mode: .recentLessons)

        XCTAssertEqual(sut.sessionPersistenceIssue, .writeFailed)
        XCTAssertTrue(sut.isSessionInteractionBlockedByPersistence)
        XCTAssertEqual(store.loadSession()?.queueSubjectIDs, [subject.id])
        XCTAssertEqual(store.loadSession()?.userAnswer, "")

        let relaunchedStore = UserDefaultsExtraStudySessionStore(
            defaults: defaults,
            key: "session",
            script: .writeFailsOnce
        )
        let relaunched = ExtraStudyViewModel(
            repository: repository,
            sessionStore: relaunchedStore
        )
        await relaunched.load()
        XCTAssertEqual(relaunched.sessionPersistenceIssue, .writeFailed)
        XCTAssertTrue(relaunched.isStudying)
        XCTAssertEqual(relaunched.userAnswer, "")

        relaunched.userAnswer = "tree"
        relaunched.submitAnswer()
        XCTAssertEqual(
            relaunched.feedback,
            .none,
            "Progress must not advance while saving is blocked."
        )

        relaunched.retrySessionPersistence()
        XCTAssertNil(relaunched.sessionPersistenceIssue)
        XCTAssertFalse(relaunched.isSessionInteractionBlockedByPersistence)
        XCTAssertEqual(relaunchedStore.loadSession()?.userAnswer, "tree")
    }

    func test_extraStudySession_corruptData_blocksNewSessionUntilExplicitReset() async throws {
        let subject = makeMeaningOnlyExtraStudySubject(id: 213, meaning: "River")
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [subject],
                recentMistakes: [],
                burnedItems: []
            )
        )
        let suiteName = "ExtraStudySessionViewModelCorruptionTests.\(UUID().uuidString)"
        let key = "session"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(Data([0xFF, 0x00]), forKey: key)
        let store = UserDefaultsExtraStudySessionStore(defaults: defaults, key: key)
        let sut = ExtraStudyViewModel(repository: repository, sessionStore: store)

        await sut.load()

        XCTAssertEqual(sut.sessionPersistenceIssue, .corrupt)
        XCTAssertFalse(sut.canStart(mode: .recentLessons))
        sut.start(mode: .recentLessons)
        XCTAssertFalse(sut.isStudying)

        sut.resetCorruptSession()
        XCTAssertNil(sut.sessionPersistenceIssue)
        XCTAssertTrue(sut.canStart(mode: .recentLessons))
        sut.start(mode: .recentLessons)
        XCTAssertTrue(sut.isStudying)
        XCTAssertNotNil(store.loadSession())
    }
}

@MainActor
private final class MockSettingsRepository: SettingsRepositoryProtocol, @unchecked Sendable {
    private(set) var settings: StudySettingsSnapshot
    private(set) var savedSettings: StudySettingsSnapshot?

    init(settings: StudySettingsSnapshot) {
        self.settings = settings
    }

    func loadStudySettings() async -> StudySettingsSnapshot {
        settings
    }

    func saveStudySettings(_ settings: StudySettingsSnapshot) async {
        self.settings = settings
        savedSettings = settings
    }
}

@MainActor
private final class MockNotificationPermissionManager: NotificationPermissionManaging {
    private(set) var state: NotificationPermissionState
    let grantsRequest: Bool
    private(set) var requestAuthorizationCalled = false
    private(set) var cancelAllCalled = false

    init(state: NotificationPermissionState, grantsRequest: Bool = true) {
        self.state = state
        self.grantsRequest = grantsRequest
    }

    func currentState() async -> NotificationPermissionState {
        state
    }

    func requestAuthorization() async throws -> Bool {
        requestAuthorizationCalled = true
        state = grantsRequest ? .authorized : .denied
        return grantsRequest
    }

    func cancelAllNotifications() {
        cancelAllCalled = true
    }
}

private actor ControlledExtraStudyLoadRepository: ExtraStudyRepositoryProtocol {
    private var requests = 0
    private var continuations: [Int: CheckedContinuation<ExtraStudySnapshot, Error>] = [:]

    func fetchExtraStudy(now _: Date) async throws -> ExtraStudySnapshot {
        requests += 1
        let request = requests
        return try await withCheckedThrowingContinuation { continuation in
            continuations[request] = continuation
        }
    }

    func waitForRequest(_ request: Int) async {
        while requests < request || continuations[request] == nil {
            await Task.yield()
        }
    }

    func resolveRequest(_ request: Int, with result: Result<ExtraStudySnapshot, Error>) {
        guard let continuation = continuations.removeValue(forKey: request) else { return }
        continuation.resume(with: result)
    }

    func totalRequests() -> Int {
        requests
    }
}

@MainActor
private final class MockExtraStudyRepository: ExtraStudyRepositoryProtocol, @unchecked Sendable {
    var snapshot: ExtraStudySnapshot
    var fetchError: Error?
    private(set) var fetchCount = 0
    private(set) var fetchedDates: [Date] = []

    init(snapshot: ExtraStudySnapshot, fetchError: Error? = nil) {
        self.snapshot = snapshot
        self.fetchError = fetchError
    }

    func fetchExtraStudy(now: Date) async throws -> ExtraStudySnapshot {
        fetchCount += 1
        fetchedDates.append(now)
        if let fetchError {
            throw fetchError
        }
        return snapshot
    }
}

private enum ExtraStudyFixtureError: LocalizedError {
    case offline

    var errorDescription: String? {
        "Offline fixture"
    }
}

@MainActor
private final class InMemoryExtraStudySessionStore: ExtraStudySessionStoring {
    private(set) var session: ExtraStudySessionSnapshot?
    private(set) var savedSessions: [ExtraStudySessionSnapshot] = []
    private(set) var clearCount = 0

    init(session: ExtraStudySessionSnapshot? = nil) {
        self.session = session
    }

    func loadSession() -> ExtraStudySessionSnapshot? {
        session
    }

    func saveSession(_ session: ExtraStudySessionSnapshot) {
        self.session = session
        savedSessions.append(session)
    }

    func clearSession() {
        session = nil
        clearCount += 1
    }
}

private final class RecordingExtraStudyQueueRandomizer: ExtraStudyQueueRandomizing {
    typealias Strategy = ([SubjectSnapshot], Int) -> [SubjectSnapshot]

    private let strategy: Strategy
    private(set) var callCount = 0

    init(strategy: @escaping Strategy) {
        self.strategy = strategy
    }

    func randomize(_ subjects: [SubjectSnapshot]) -> [SubjectSnapshot] {
        callCount += 1
        return strategy(subjects, callCount)
    }
}

@MainActor
private struct ExtraStudyMeaningPrecedenceTests {
    @Test("An accepted Meaning remains correct when contradictory auxiliary data repeats it")
    func acceptedMeaningPrecedenceControlsGrading() async {
        let subject = SubjectSnapshot(
            id: 4_102,
            object: "radical",
            characters: "部屋",
            slug: "room",
            level: 9,
            meanings: [
                MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)
            ],
            readings: [],
            auxiliaryMeanings: [
                AuxiliaryMeaning(meaning: "room.", type: "blacklist")
            ]
        )
        let sut = ExtraStudyViewModel(
            repository: MockExtraStudyRepository(
                snapshot: ExtraStudySnapshot(
                    recentLessons: [subject],
                    recentMistakes: [],
                    burnedItems: []
                )
            )
        )

        await sut.load()
        sut.start(mode: .recentLessons)
        sut.userAnswer = " room, "
        sut.submitAnswer()

        #expect(sut.feedback == .correct)
        #expect(sut.completedQuestionCount == 1)
        #expect(sut.auxiliaryFeedback == nil)
    }

}

@MainActor
@Suite("Extra Study lifecycle progress")
private struct ExtraStudyLifecycleProgressTests {
    @Test("Subject-detail sheet preserves a held Recent Mistakes refresh owner")
    func subjectDetailSheetDoesNotCancelHeldRecentMistakesRefresh() async {
        let initial = makeSubject(id: 480, meaning: "Initial")
        let current = makeSubject(id: 481, meaning: "Current")
        let repository = ControlledExtraStudyLoadRepository()
        let now = Date(timeIntervalSince1970: 1_725_000_000)
        let sut = ExtraStudyViewModel(repository: repository, clock: { now })

        let initialLoad = Task { await sut.load(now: now) }
        await repository.waitForRequest(1)
        await repository.resolveRequest(
            1,
            with: .success(
                ExtraStudySnapshot(
                    recentLessons: [],
                    recentMistakes: [initial],
                    burnedItems: [],
                    recentMistakesValidUntil: now.addingTimeInterval(30)
                )
            )
        )
        await initialLoad.value
        sut.start(mode: .recentMistakes)

        let heldRefresh = Task { await sut.refreshRecentMistakes() }
        await repository.waitForRequest(2)

        #expect(sut.isLoadInProgress)
        await repository.resolveRequest(
            2,
            with: .success(
                ExtraStudySnapshot(
                    recentLessons: [],
                    recentMistakes: [current],
                    burnedItems: [],
                    recentMistakesValidUntil: now.addingTimeInterval(60)
                )
            )
        )
        await heldRefresh.value

        #expect(sut.state == .loaded)
        #expect(sut.snapshot.recentMistakes.map(\.id) == [current.id])
        #expect(sut.currentSubject?.id == initial.id)
        #expect(sut.recentMistakesRequiresRefresh == false)
        #expect(sut.isLoadInProgress == false)
    }

    @Test("Ancestor departure permits a replacement load and rejects the held result")
    func ancestorDepartureMakesHeldLoadStaleBeforeReentry() async {
        let stale = makeSubject(id: 490, meaning: "Stale")
        let current = makeSubject(id: 491, meaning: "Current")
        let repository = ControlledExtraStudyLoadRepository()
        let sut = ExtraStudyViewModel(repository: repository)
        let now = Date(timeIntervalSince1970: 1_725_000_000)

        let heldLoad = Task { await sut.load(now: now) }
        await repository.waitForRequest(1)

        sut.cancelLoadForRouteExit()

        #expect(sut.state == .idle)
        #expect(sut.isLoadInProgress == false)

        let replacementLoad = Task { await sut.load(now: now) }
        await repository.waitForRequest(2)
        await repository.resolveRequest(
            2,
            with: .success(
                ExtraStudySnapshot(
                    recentLessons: [current],
                    recentMistakes: [],
                    burnedItems: []
                )
            )
        )
        await replacementLoad.value

        #expect(sut.state == .loaded)
        #expect(sut.snapshot.recentLessons.map(\.id) == [current.id])
        #expect(sut.isLoadInProgress == false)

        await repository.resolveRequest(
            1,
            with: .success(
                ExtraStudySnapshot(
                    recentLessons: [stale],
                    recentMistakes: [],
                    burnedItems: []
                )
            )
        )
        await heldLoad.value

        let requestCount = await repository.totalRequests()
        #expect(sut.state == .loaded)
        #expect(sut.snapshot.recentLessons.map(\.id) == [current.id])
        #expect(sut.isLoadInProgress == false)
        #expect(requestCount == 2)
    }


    @Test(
        "Whole-subject modes keep stable remaining and total counts",
        arguments: [ExtraStudyMode.recentLessons, .burnedItems]
    )
    func wholeSubjectModesKeepCycleProgress(mode: ExtraStudyMode) async {
        let first = makeSubject(id: 501, meaning: "First")
        let second = makeSubject(id: 502, meaning: "Second")
        let subjects = [first, second]
        let snapshot = ExtraStudySnapshot(
            recentLessons: mode == .recentLessons ? subjects : [],
            recentMistakes: [],
            burnedItems: mode == .burnedItems ? subjects : []
        )
        let sut = ExtraStudyViewModel(
            repository: MockExtraStudyRepository(snapshot: snapshot)
        )

        await sut.load()

        #expect(
            sut.availabilityProgress(for: mode)
                == .remainingOfTotal(remaining: 2, total: 2)
        )

        sut.start(mode: mode)
        #expect(
            sut.currentModeProgress
                == .remainingOfTotal(remaining: 2, total: 2)
        )

        sut.userAnswer = "First"
        sut.submitAnswer()

        #expect(sut.completedQuestionCount == 1)
        #expect(sut.completedSubjectCount == 0)
        #expect(
            sut.currentModeProgress
                == .remainingOfTotal(remaining: 2, total: 2),
            "A subject remains until the learner continues past its last required question."
        )

        sut.continueAfterFeedback()

        #expect(sut.completedSubjectCount == 1)
        #expect(
            sut.currentModeProgress
                == .remainingOfTotal(remaining: 1, total: 2)
        )
    }

    @Test(
        "Whole-subject progress restores the exact subject and question boundary",
        arguments: [ExtraStudyMode.recentLessons, .burnedItems]
    )
    func wholeSubjectProgressRestoresExactQuestionBoundary(mode: ExtraStudyMode) async {
        let first = SubjectSnapshot(
            id: 521,
            object: "vocabulary",
            characters: "部屋",
            slug: "room",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)]
        )
        let second = makeSubject(id: 522, meaning: "Second")
        let subjects = [first, second]
        let snapshot = ExtraStudySnapshot(
            recentLessons: mode == .recentLessons ? subjects : [],
            recentMistakes: [],
            burnedItems: mode == .burnedItems ? subjects : []
        )
        let repository = MockExtraStudyRepository(snapshot: snapshot)
        let store = InMemoryExtraStudySessionStore()
        let initial = ExtraStudyViewModel(repository: repository, sessionStore: store)

        await initial.load()
        initial.start(mode: mode)
        initial.userAnswer = "Room"
        initial.submitAnswer()
        initial.continueAfterFeedback()

        #expect(initial.questionType == .reading)
        #expect(initial.subjectProgressText == "Subjects: 0 of 2 complete")
        #expect(initial.questionProgressText == "Questions: 1 of 3 complete")
        #expect(initial.currentModeProgress == .remainingOfTotal(remaining: 2, total: 2))

        let readingRestored = ExtraStudyViewModel(
            repository: repository,
            sessionStore: store
        )
        await readingRestored.load()

        #expect(readingRestored.currentSubject?.id == first.id)
        #expect(readingRestored.questionType == .reading)
        #expect(readingRestored.subjectProgressText == "Subjects: 0 of 2 complete")
        #expect(readingRestored.questionProgressText == "Questions: 1 of 3 complete")
        #expect(
            readingRestored.currentModeProgress
                == .remainingOfTotal(remaining: 2, total: 2)
        )

        readingRestored.userAnswer = "heya"
        readingRestored.submitAnswer()
        readingRestored.continueAfterFeedback()

        let nextSubjectRestored = ExtraStudyViewModel(
            repository: repository,
            sessionStore: store
        )
        await nextSubjectRestored.load()

        #expect(nextSubjectRestored.currentSubject?.id == second.id)
        #expect(nextSubjectRestored.questionType == .meaning)
        #expect(nextSubjectRestored.subjectProgressText == "Subjects: 1 of 2 complete")
        #expect(nextSubjectRestored.questionProgressText == "Questions: 2 of 3 complete")
        #expect(
            nextSubjectRestored.currentModeProgress
                == .remainingOfTotal(remaining: 1, total: 2)
        )
    }

    @Test("Pending rollover orders remain independent across modes and relaunch")
    func pendingRolloverOrdersSurviveAnotherModeAndRelaunch() async {
        let recentLessons = [
            makeSubject(id: 531, meaning: "Lesson One"),
            makeSubject(id: 532, meaning: "Lesson Two")
        ]
        let burnedItems = [
            makeSubject(id: 541, meaning: "Burned One"),
            makeSubject(id: 542, meaning: "Burned Two")
        ]
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: recentLessons,
                recentMistakes: [],
                burnedItems: burnedItems
            )
        )
        let store = InMemoryExtraStudySessionStore()
        let randomizer = RecordingExtraStudyQueueRandomizer { subjects, _ in subjects }
        let initial = ExtraStudyViewModel(
            repository: repository,
            sessionStore: store,
            rolloverRandomizer: randomizer
        )

        await initial.load()
        initial.start(mode: .recentLessons)
        completeMeaningOnlyQueue(initial)
        await initial.returnToModes()
        initial.start(mode: .burnedItems)
        completeMeaningOnlyQueue(initial)
        await initial.returnToModes()

        let relaunched = ExtraStudyViewModel(
            repository: repository,
            sessionStore: store,
            rolloverRandomizer: randomizer
        )
        await relaunched.load()

        #expect(relaunched.hasResumableSession == false)
        relaunched.start(mode: .recentLessons)
        #expect(relaunched.currentSubject?.id == 532)

        let activeRelaunched = ExtraStudyViewModel(
            repository: repository,
            sessionStore: store,
            rolloverRandomizer: randomizer
        )
        await activeRelaunched.load()

        #expect(activeRelaunched.currentSubject?.id == 532)
        completeMeaningOnlyQueue(activeRelaunched)
        await activeRelaunched.returnToModes()
        activeRelaunched.start(mode: .burnedItems)

        #expect(activeRelaunched.currentSubject?.id == 542)
        #expect(randomizer.callCount == 2)
    }

    @Test("Invalid pending rollover history fails closed")
    func invalidPendingRolloverHistoryIsQuarantined() async {
        let current = makeSubject(id: 551, meaning: "Current")
        let invalid = ExtraStudySessionSnapshot(
            phase: .active,
            modeRawValue: ExtraStudyMode.recentLessons.rawValue,
            queueSubjectIDs: [current.id],
            queueSubjects: [ExtraStudySessionSubject(subject: current)],
            currentIndex: 0,
            questionType: .meaning,
            feedback: .none,
            userAnswer: "",
            completedQuestionCount: 0,
            completedSubjectCount: 0,
            pendingRolloverSubjectIDsByModeRawValue: ["future-mode": [999]]
        )
        let store = InMemoryExtraStudySessionStore(session: invalid)
        let sut = ExtraStudyViewModel(
            repository: MockExtraStudyRepository(
                snapshot: ExtraStudySnapshot(
                    recentLessons: [current],
                    recentMistakes: [],
                    burnedItems: []
                )
            ),
            sessionStore: store
        )

        await sut.load()

        #expect(sut.hasResumableSession == false)
        #expect(sut.sessionPersistenceIssue == .corrupt)
        #expect(store.session == nil)
        #expect(store.clearCount == 1)
    }

    @Test("Recent Mistakes expires and refreshes without rewriting a saved queue")
    func recentMistakesSeparatesWindowAvailabilityFromSessionProgress() async {
        var now = Date(timeIntervalSince1970: 1_725_000_000)
        let firstDeadline = now.addingTimeInterval(30)
        let secondDeadline = now.addingTimeInterval(120)
        let first = makeSubject(id: 511, meaning: "First")
        let second = makeSubject(id: 512, meaning: "Second")
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [],
                recentMistakes: [first, second],
                burnedItems: [],
                recentMistakesValidUntil: firstDeadline
            )
        )
        let store = InMemoryExtraStudySessionStore()
        let sut = ExtraStudyViewModel(
            repository: repository,
            sessionStore: store,
            clock: { now }
        )

        await sut.load(now: now)
        sut.start(mode: .recentMistakes)

        #expect(sut.totalSubjectCount == 2)
        #expect(sut.currentModeProgress == .recentMistakes(count: 2))
        #expect(sut.recentMistakesObservedAt == now)
        #expect(sut.recentMistakesRefreshDeadline == firstDeadline)
        #expect(sut.canStart(mode: .recentMistakes, at: now))

        repository.snapshot = ExtraStudySnapshot(
            recentLessons: [],
            recentMistakes: [second],
            burnedItems: [],
            recentMistakesValidUntil: secondDeadline
        )
        now = now.addingTimeInterval(29)

        #expect(sut.currentModeProgress == .recentMistakes(count: 2))

        now = now.addingTimeInterval(1)

        #expect(sut.currentModeProgress == .recentMistakesUnavailable)
        #expect(
            sut.availabilityProgress(for: .recentMistakes, at: now)
                == .recentMistakesUnavailable
        )
        #expect(sut.canStart(mode: .recentMistakes, at: now) == false)

        await sut.refreshRecentMistakesOnForeground()

        #expect(sut.totalSubjectCount == 2, "Refreshing must not rewrite an interrupted queue.")
        #expect(sut.currentModeProgress == .recentMistakes(count: 1))
        #expect(sut.remainingItemProgressText == "1 mistake in the last 24 hours")
        #expect(sut.recentMistakesObservedAt == now)
        #expect(sut.recentMistakesRefreshDeadline == secondDeadline)
        #expect(repository.fetchCount == 2)
        #expect(sut.canStart(mode: .recentMistakes, at: now))

        repository.fetchError = NetworkError.noConnection
        now = secondDeadline
        await sut.refreshRecentMistakesOnForeground()

        #expect(sut.state == .failed(NetworkError.noConnection.localizedDescription))
        #expect(sut.currentModeProgress == .recentMistakesUnavailable)
        #expect(sut.canStart(mode: .recentMistakes, at: now) == false)
        #expect(sut.totalSubjectCount == 2, "An offline refresh must preserve saved progress.")
    }

    private func makeSubject(id: Int, meaning: String) -> SubjectSnapshot {
        SubjectSnapshot(
            id: id,
            object: "radical",
            characters: "一",
            slug: meaning.lowercased(),
            level: 1,
            meanings: [MeaningSnapshot(meaning: meaning, primary: true, acceptedAnswer: true)],
            readings: []
        )
    }

    private func completeMeaningOnlyQueue(_ sut: ExtraStudyViewModel) {
        while let subject = sut.currentSubject {
            sut.userAnswer = subject.primaryMeaning ?? ""
            sut.submitAnswer()
            guard sut.feedback == .correct else {
                Issue.record("Expected a meaning-only fixture answer to be correct.")
                return
            }
            sut.continueAfterFeedback()
        }
    }
}

@MainActor
private struct ExtraStudyPronunciationRecoveryTests {
    @Test("Scene interruption stops only Extra Study pronunciation")
    func sceneInterruptionStopsOnlyExtraStudyPronunciation() {
        for phase in [ScenePhase.inactive, .background] {
            let extraStudyPlayer = ExtraStudySceneAudioPlayer()
            let extraStudyAudio = AudioPlaybackService(
                requestPolicy: .denyAll,
                playerFactory: { _, _ in extraStudyPlayer }
            )
            let localURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("extra-study-scene-audio.wav")
            extraStudyAudio.play(url: localURL, owner: .extraStudy)

            let shouldRefresh = ExtraStudySceneLifecycle.handle(
                phase,
                audioService: extraStudyAudio
            )

            #expect(shouldRefresh == false)
            #expect(extraStudyAudio.isPlaying == false)
            #expect(extraStudyPlayer.pauseCallCount == 1)

            let reviewPlayer = ExtraStudySceneAudioPlayer()
            let reviewAudio = AudioPlaybackService(
                requestPolicy: .denyAll,
                playerFactory: { _, _ in reviewPlayer }
            )
            reviewAudio.play(url: localURL, owner: .reviews)

            _ = ExtraStudySceneLifecycle.handle(
                phase,
                audioService: reviewAudio
            )

            #expect(reviewAudio.isPlaying)
            #expect(reviewAudio.currentOwner == .reviews)
            #expect(reviewPlayer.pauseCallCount == 0)
        }
    }

    @Test("Active scene refreshes queues without interrupting pronunciation")
    func activeSceneRefreshesWithoutStoppingPronunciation() {
        let player = ExtraStudySceneAudioPlayer()
        let audio = AudioPlaybackService(
            requestPolicy: .denyAll,
            playerFactory: { _, _ in player }
        )
        let localURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("extra-study-active-scene-audio.wav")
        audio.play(url: localURL, owner: .extraStudy)

        let shouldRefresh = ExtraStudySceneLifecycle.handle(
            .active,
            audioService: audio
        )

        #expect(shouldRefresh)
        #expect(audio.isPlaying)
        #expect(audio.currentOwner == .extraStudy)
        #expect(player.pauseCallCount == 0)
    }

    @Test("A new session persists one injected pronunciation choice across relaunch")
    func stableVoiceSelectionAcrossRelaunch() async throws {
        let subject = makeAudioSubject()
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [],
                recentMistakes: [subject],
                burnedItems: []
            )
        )
        let store = InMemoryExtraStudySessionStore()
        let settings = MockStudySettingsRepository(settings: makeAudioSettings(voice: .random))
        let initial = ExtraStudyViewModel(
            repository: repository,
            settingsRepository: settings,
            sessionStore: store,
            pronunciationSeedGenerator: FixedExtraStudyPronunciationSeedGenerator(seed: 3)
        )

        await advanceToCorrectReading(initial)
        let initialAudio = try #require(initial.selectedPronunciationAudio)

        #expect(store.session?.pronunciationSelectionSeed == 3)
        #expect(initialAudio.metadata?.voiceActorName == "Kyoko")

        let relaunched = ExtraStudyViewModel(
            repository: repository,
            settingsRepository: settings,
            sessionStore: store,
            pronunciationSeedGenerator: FixedExtraStudyPronunciationSeedGenerator(seed: 999)
        )
        await relaunched.load()

        #expect(relaunched.feedback == .correct)
        #expect(relaunched.questionType == .reading)
        #expect(relaunched.selectedPronunciationAudio == initialAudio)
        #expect(store.session?.pronunciationSelectionSeed == 3)
    }

    @Test("Random pronunciation gives each logical voice one candidate")
    func duplicateEncodingsDoNotBiasRandomVoiceSelection() async throws {
        let subject = makeAudioSubject()
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [],
                recentMistakes: [subject],
                burnedItems: []
            )
        )
        let settings = MockStudySettingsRepository(settings: makeAudioSettings(voice: .random))
        let sut = ExtraStudyViewModel(
            repository: repository,
            settingsRepository: settings,
            pronunciationSeedGenerator: FixedExtraStudyPronunciationSeedGenerator(seed: 3)
        )

        await advanceToCorrectReading(sut)
        let selectedAudio = try #require(sut.selectedPronunciationAudio)

        #expect(selectedAudio.metadata?.voiceActorName == "Kyoko")
        #expect(selectedAudio.url == "file:///tmp/extra-study-kyoko.wav")
    }

    @Test("A strict voice policy explains an unavailable pronunciation")
    func unavailableStrictVoiceIsUserVisible() async {
        let subject = makeAudioSubject(includeFeminineVoice: false)
        let repository = MockExtraStudyRepository(
            snapshot: ExtraStudySnapshot(
                recentLessons: [],
                recentMistakes: [subject],
                burnedItems: []
            )
        )
        let settings = MockStudySettingsRepository(
            settings: makeAudioSettings(voice: .feminineOnly)
        )
        let sut = ExtraStudyViewModel(
            repository: repository,
            settingsRepository: settings,
            pronunciationSeedGenerator: FixedExtraStudyPronunciationSeedGenerator(seed: 0)
        )

        await advanceToCorrectReading(sut)

        #expect(sut.selectedPronunciationAudio == nil)
        #expect(
            sut.pronunciationUnavailableMessage
                == "No feminine pronunciation is available for this item."
        )
        #expect(sut.feedback == .correct)
        #expect(sut.completedQuestionCount == 2)
    }

    @Test("A seedless legacy feedback snapshot is upgraded without losing study state")
    func legacySessionGetsStableSeedDuringRestoration() async throws {
        let subject = makeAudioSubject()
        let legacySession = ExtraStudySessionSnapshot(
            phase: .active,
            modeRawValue: ExtraStudyMode.recentMistakes.rawValue,
            queueSubjectIDs: [subject.id],
            queueSubjects: [ExtraStudySessionSubject(subject: subject)],
            currentIndex: 0,
            questionType: .reading,
            feedback: .correct,
            userAnswer: "へや",
            completedQuestionCount: 2,
            completedSubjectCount: 0
        )
        let store = InMemoryExtraStudySessionStore(session: legacySession)
        let repository = MockExtraStudyRepository(snapshot: .empty)
        let settings = MockStudySettingsRepository(settings: makeAudioSettings(voice: .random))
        let initial = ExtraStudyViewModel(
            repository: repository,
            settingsRepository: settings,
            sessionStore: store,
            pronunciationSeedGenerator: FixedExtraStudyPronunciationSeedGenerator(seed: 3)
        )

        await initial.load()
        let upgradedAudio = try #require(initial.selectedPronunciationAudio)

        #expect(store.session?.pronunciationSelectionSeed == 3)
        #expect(initial.feedback == .correct)
        #expect(initial.userAnswer == "へや")
        #expect(initial.completedQuestionCount == 2)

        let relaunched = ExtraStudyViewModel(
            repository: repository,
            settingsRepository: settings,
            sessionStore: store,
            pronunciationSeedGenerator: FixedExtraStudyPronunciationSeedGenerator(seed: 0)
        )
        await relaunched.load()

        #expect(relaunched.selectedPronunciationAudio == upgradedAudio)
        #expect(relaunched.userAnswer == "へや")
        #expect(relaunched.completedQuestionCount == 2)
    }

    private func advanceToCorrectReading(_ sut: ExtraStudyViewModel) async {
        await sut.load()
        sut.start(mode: .recentMistakes)
        sut.userAnswer = "Room"
        sut.submitAnswer()
        sut.continueAfterFeedback()

        #expect(sut.questionType == .reading)
        #expect(sut.pronunciationAudioURL == nil)

        sut.userAnswer = "heya"
        sut.submitAnswer()

        #expect(sut.feedback == .correct)
    }

    private func makeAudioSettings(
        voice: PronunciationVoicePreference
    ) -> StudySettingsSnapshot {
        StudySettingsSnapshot(
            pronunciationVoicePreference: voice,
            lessonAudioAutoplay: false,
            reviewAudioAutoplay: false,
            extraStudyAudioAutoplay: true,
            lessonBatchSize: 5,
            undoButtonEnabled: true,
            lastSyncDate: nil
        )
    }

    private func makeAudioSubject(
        includeFeminineVoice: Bool = true
    ) -> SubjectSnapshot {
        var audios = [
            pronunciationAudio(
                url: "file:///tmp/extra-study-kenichi.mp3",
                contentType: "audio/mpeg",
                gender: "male",
                sourceID: 1,
                voiceActorID: 1,
                voiceActorName: "Kenichi"
            ),
            pronunciationAudio(
                url: "file:///tmp/extra-study-kenichi.ogg",
                contentType: "audio/ogg",
                gender: "male",
                sourceID: 1,
                voiceActorID: 1,
                voiceActorName: "Kenichi"
            )
        ]
        if includeFeminineVoice {
            audios.append(
                pronunciationAudio(
                    url: "file:///tmp/extra-study-kyoko.wav",
                    contentType: "audio/wav",
                    gender: "female",
                    sourceID: 2,
                    voiceActorID: 2,
                    voiceActorName: "Kyoko"
                )
            )
        }
        return SubjectSnapshot(
            id: 100,
            object: "vocabulary",
            characters: "部屋",
            slug: "部屋",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)],
            pronunciationAudios: audios
        )
    }

    private func pronunciationAudio(
        url: String,
        contentType: String,
        gender: String,
        sourceID: Int,
        voiceActorID: Int,
        voiceActorName: String
    ) -> PronunciationAudio {
        PronunciationAudio(
            url: url,
            contentType: contentType,
            metadata: AudioMetadata(
                gender: gender,
                sourceID: sourceID,
                pronunciation: "へや",
                voiceActorID: voiceActorID,
                voiceActorName: voiceActorName,
                voiceDescription: "Fixture voice"
            )
        )
    }
}

@MainActor
private final class ExtraStudySceneAudioPlayer: AudioPlayerHandling {
    private(set) var pauseCallCount = 0

    var finishNotificationObject: AnyObject? {
        self
    }

    func play() {}

    func pause() {
        pauseCallCount += 1
    }
}

private struct FixedExtraStudyPronunciationSeedGenerator:
    ExtraStudyPronunciationSeedGenerating
{
    let seed: Int

    func makeSeed() -> Int {
        seed
    }
}
