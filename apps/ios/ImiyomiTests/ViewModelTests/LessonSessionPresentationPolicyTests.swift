import XCTest
import WaniKaniCore
@testable import WaniKani

@MainActor
final class LessonSessionPresentationPolicyTests: XCTestCase {
    private var repository: MockLessonSessionRepository!
    private var studyMaterialRepository: MockStudyMaterialRepository!
    private var sut: LessonSessionViewModel!

    override func setUp() {
        super.setUp()
        repository = MockLessonSessionRepository()
        studyMaterialRepository = MockStudyMaterialRepository()
        sut = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository
        )
    }

    override func tearDown() {
        sut = nil
        repository = nil
        studyMaterialRepository = nil
        super.tearDown()
    }

    func test_shouldMoveFocus_whenStudySubjectChanges_returnsTrueOnlyForNewStudySubject() {
        XCTAssertTrue(
            LessonStudyAccessibilityFocusPolicy.shouldMoveFocus(
                fromSubjectID: 101,
                toSubjectID: 101,
                fromState: .loading,
                toState: .studying
            )
        )
        XCTAssertTrue(
            LessonStudyAccessibilityFocusPolicy.shouldMoveFocus(
                fromSubjectID: 101,
                toSubjectID: 102,
                fromState: .studying,
                toState: .studying
            )
        )
        XCTAssertFalse(
            LessonStudyAccessibilityFocusPolicy.shouldMoveFocus(
                fromSubjectID: 101,
                toSubjectID: 101,
                fromState: .studying,
                toState: .studying
            )
        )
        XCTAssertFalse(
            LessonStudyAccessibilityFocusPolicy.shouldMoveFocus(
                fromSubjectID: 101,
                toSubjectID: 102,
                fromState: .quizzing,
                toState: .quizzing
            )
        )
        XCTAssertFalse(
            LessonStudyAccessibilityFocusPolicy.shouldMoveFocus(
                fromSubjectID: 101,
                toSubjectID: nil,
                fromState: .loading,
                toState: .studying
            )
        )
    }

    func test_studyAccessibilityFocusIntent_pickerDismissedWithoutDeferredTransition_returnsNil() {
        var intent = LessonStudyAccessibilityFocusIntent()
        _ = intent.beginPickerPresentation()

        XCTAssertNil(
            intent.resolvePickerDismissal(
                currentSubjectID: 101,
                state: .studying
            )
        )
        XCTAssertNil(intent.deferredSubjectID)
    }

    func test_studyAccessibilityFocusIntent_successfulPickerCompletion_defersAndConsumesMatchingSubject() {
        var intent = LessonStudyAccessibilityFocusIntent()
        let presentationID = intent.beginPickerPresentation()

        intent.recordSuccessfulPickerCompletion(
            currentSubjectID: 102,
            state: .studying,
            presentationID: presentationID
        )
        XCTAssertEqual(intent.deferredSubjectID, 102)
        XCTAssertEqual(
            intent.resolvePickerDismissal(
                currentSubjectID: 102,
                state: .studying
            ),
            102
        )
        XCTAssertNil(intent.deferredSubjectID)
    }

    func test_studyAccessibilityFocusIntent_successfulPickerCompletionWithSameSubject_defersFocus() {
        var intent = LessonStudyAccessibilityFocusIntent()
        let presentationID = intent.beginPickerPresentation()

        XCTAssertNil(
            intent.resolveTransition(
                fromSubjectID: 101,
                toSubjectID: 101,
                fromState: .studying,
                toState: .studying,
                isLessonPickerPresented: true
            )
        )
        intent.recordSuccessfulPickerCompletion(
            currentSubjectID: 101,
            state: .studying,
            presentationID: presentationID
        )

        XCTAssertEqual(intent.deferredSubjectID, 101)
        XCTAssertEqual(
            intent.resolvePickerDismissal(
                currentSubjectID: 101,
                state: .studying
            ),
            101
        )
    }

    func test_studyAccessibilityFocusIntent_pickerDismissalWithStaleSubject_clearsIntentWithoutFocus() {
        var intent = LessonStudyAccessibilityFocusIntent()
        let presentationID = intent.beginPickerPresentation()
        intent.recordSuccessfulPickerCompletion(
            currentSubjectID: 102,
            state: .studying,
            presentationID: presentationID
        )

        XCTAssertNil(
            intent.resolvePickerDismissal(
                currentSubjectID: 101,
                state: .studying
            )
        )
        XCTAssertNil(intent.deferredSubjectID)
    }

    func test_studyAccessibilityFocusIntent_lateCompletionAfterDismissalAndReopen_doesNotRefocusOnCancel() {
        var intent = LessonStudyAccessibilityFocusIntent()
        let dismissedPresentationID = intent.beginPickerPresentation()

        XCTAssertNil(
            intent.resolvePickerDismissal(
                currentSubjectID: 101,
                state: .studying
            )
        )
        intent.recordSuccessfulPickerCompletion(
            currentSubjectID: 101,
            state: .studying,
            presentationID: dismissedPresentationID
        )

        let reopenedPresentationID = intent.beginPickerPresentation()
        XCTAssertNotEqual(reopenedPresentationID, dismissedPresentationID)
        XCTAssertNil(
            intent.resolvePickerDismissal(
                currentSubjectID: 101,
                state: .studying
            )
        )
        XCTAssertNil(intent.deferredSubjectID)
    }

    func test_studySubjectAccessibilityPresentation_ordersPhaseAndPositionBeforeIdentity() {
        let subject = SubjectSnapshot(
            id: 201,
            object: "radical",
            characters: "木",
            slug: "tree",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "Tree", primary: true, acceptedAnswer: true)],
            readings: []
        )
        let presentation = LessonStudySubjectAccessibilityPresentation(
            progressText: "1/3",
            subject: LessonRelatedSubjectPresentation(subject: subject)
        )

        XCTAssertEqual(
            presentation.semanticOrder,
            ["Study", "Subject 1/3", "Lesson subject", "木, Radical, Tree"]
        )
        XCTAssertEqual(
            presentation.accessibilityLabel,
            "Study, Subject 1/3, Lesson subject, 木, Radical, Tree"
        )
    }

    func test_contextSentencePresentations_duplicateContent_preservesSourceOrderWithStableSubjectScopedIdentity() {
        let subject = SubjectSnapshot(
            id: 101,
            object: "vocabulary",
            characters: "学校",
            slug: "school",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "がっこう", primary: true, acceptedAnswer: true)],
            contextSentences: [
                ContextSentence(en: "I go to school.", ja: "学校に行く。"),
                ContextSentence(en: "I go to school.", ja: "学校に行く。")
            ]
        )

        let presentations = LessonContextSentencePresentation.presentations(for: subject)

        XCTAssertEqual(Set(presentations.map(\.id)).count, 2)
        XCTAssertEqual(presentations.map(\.id.duplicateOccurrence), [0, 1])
        XCTAssertTrue(presentations.allSatisfy { $0.id.subjectID == 101 })
        XCTAssertEqual(presentations.map(\.japanese), ["学校に行く。", "学校に行く。"])
        XCTAssertEqual(presentations.map(\.english), ["I go to school.", "I go to school."])
        XCTAssertEqual(
            presentations.map(\.accessibilityLabel),
            [
                "学校に行く。, I go to school.",
                "学校に行く。, I go to school."
            ]
        )
    }

    func test_contextSentencePresentations_insertionBeforeExistingRows_keepsExistingContentIdentity() {
        let original = makeVocabularySubject(
            id: 101,
            contextSentences: [
                ContextSentence(en: "First translation", ja: "最初"),
                ContextSentence(en: "Second translation", ja: "二番目")
            ]
        )
        let inserted = makeVocabularySubject(
            id: 101,
            contextSentences: [
                ContextSentence(en: "New translation", ja: "新規"),
                ContextSentence(en: "First translation", ja: "最初"),
                ContextSentence(en: "Second translation", ja: "二番目")
            ]
        )

        let originalByJapanese = Dictionary(
            uniqueKeysWithValues: LessonContextSentencePresentation.presentations(for: original)
                .map { ($0.japanese, $0.id) }
        )
        let insertedByJapanese = Dictionary(
            uniqueKeysWithValues: LessonContextSentencePresentation.presentations(for: inserted)
                .map { ($0.japanese, $0.id) }
        )

        XCTAssertEqual(originalByJapanese["最初"], insertedByJapanese["最初"])
        XCTAssertEqual(originalByJapanese["二番目"], insertedByJapanese["二番目"])
    }

    func test_contextSentencePresentations_reorderedRows_keepContentIdentityAndNewSourceOrder() {
        let original = makeVocabularySubject(
            id: 101,
            contextSentences: [
                ContextSentence(en: "First translation", ja: "最初"),
                ContextSentence(en: "Second translation", ja: "二番目")
            ]
        )
        let reordered = makeVocabularySubject(
            id: 101,
            contextSentences: [
                ContextSentence(en: "Second translation", ja: "二番目"),
                ContextSentence(en: "First translation", ja: "最初")
            ]
        )

        let originalPresentations = LessonContextSentencePresentation.presentations(for: original)
        let reorderedPresentations = LessonContextSentencePresentation.presentations(for: reordered)

        XCTAssertEqual(reorderedPresentations.map(\.japanese), ["二番目", "最初"])
        XCTAssertEqual(originalPresentations[0].id, reorderedPresentations[1].id)
        XCTAssertEqual(originalPresentations[1].id, reorderedPresentations[0].id)
    }

    func test_contextSentencePresentations_exactDuplicates_useOccurrenceSemanticsWithoutCollapsingRows() {
        let subject = makeVocabularySubject(
            id: 101,
            contextSentences: [
                ContextSentence(en: "Duplicate", ja: "同じ"),
                ContextSentence(en: "Duplicate", ja: "同じ"),
                ContextSentence(en: "Distinct", ja: "別")
            ]
        )

        let presentations = LessonContextSentencePresentation.presentations(for: subject)

        XCTAssertEqual(presentations.map(\.japanese), ["同じ", "同じ", "別"])
        XCTAssertEqual(presentations.map(\.id.duplicateOccurrence), [0, 1, 0])
        XCTAssertEqual(Set(presentations.map(\.id)).count, 3)
    }

    func test_hintIdentity_twoSubjectTransitionAndHintFamily_neverReuseExpandedStateKey() {
        let firstMeaning = LessonHintIdentity(subjectID: 101, family: .meaning)
        let firstMeaningRecreated = LessonHintIdentity(subjectID: 101, family: .meaning)
        let firstReading = LessonHintIdentity(subjectID: 101, family: .reading)
        let secondMeaning = LessonHintIdentity(subjectID: 102, family: .meaning)

        XCTAssertEqual(firstMeaning, firstMeaningRecreated)
        XCTAssertNotEqual(firstMeaning, firstReading)
        XCTAssertNotEqual(firstMeaning, secondMeaning)
        XCTAssertNotEqual(firstReading, secondMeaning)
    }

    func test_mnemonicSectionPresentation_matchesOfficialKanjiAndVocabularyTerminology() {
        XCTAssertEqual(
            LessonMnemonicSectionPresentation.title(
                for: .meaning,
                subjectObject: "kanji"
            ),
            "Meaning Mnemonic"
        )
        XCTAssertEqual(
            LessonMnemonicSectionPresentation.title(
                for: .reading,
                subjectObject: "kanji"
            ),
            "Reading Mnemonic"
        )
        XCTAssertEqual(
            LessonMnemonicSectionPresentation.title(
                for: .meaning,
                subjectObject: "vocabulary"
            ),
            "Meaning Explanation"
        )
        XCTAssertEqual(
            LessonMnemonicSectionPresentation.title(
                for: .reading,
                subjectObject: "vocabulary"
            ),
            "Reading Explanation"
        )
        XCTAssertEqual(
            LessonMnemonicSectionPresentation.title(
                for: .meaning,
                subjectObject: "kana_vocabulary"
            ),
            "Meaning Explanation"
        )
        XCTAssertEqual(
            LessonMnemonicSectionPresentation.title(
                for: .reading,
                subjectObject: "kana_vocabulary"
            ),
            "Reading Explanation"
        )
    }

    func test_mnemonicContentPresentation_omitsBlankContentAndPreservesAuthoredMarkup() {
        XCTAssertNil(
            LessonMnemonicContentPresentation(
                text: " \n\t ",
                hint: "This must not create a hint without a mnemonic."
            )
        )

        let authoredText = "Start with <kanji>学</kanji>.\n\nThen keep the authored spacing intact."
        let presentation = LessonMnemonicContentPresentation(
            text: authoredText,
            hint: " \n "
        )

        XCTAssertEqual(presentation?.text, authoredText)
        XCTAssertNil(presentation?.hint)

        let authoredHint = "Remember <reading>こう</reading>."
        XCTAssertEqual(
            LessonMnemonicContentPresentation(
                text: authoredText,
                hint: authoredHint
            )?.hint,
            authoredHint
        )
    }

    func test_studyLayoutMode_accessibilitySizeStacksPatternsAndReservesMeasuredFooter() {
        let standard = LessonStudyLayoutMode(isAccessibilitySize: false)
        let accessibility = LessonStudyLayoutMode(isAccessibilitySize: true)

        XCTAssertFalse(standard.stacksUsagePatterns)
        XCTAssertFalse(standard.reservesMeasuredFooterHeight)
        XCTAssertTrue(accessibility.stacksUsagePatterns)
        XCTAssertTrue(accessibility.reservesMeasuredFooterHeight)
    }

    func test_wordTypePresentation_preservesOrderAndHumanizesEveryAuthoritativeValue() {
        let subject = makeVocabularySubject(
            id: 101,
            partsOfSpeech: ["godan_verb", "intransitive_verb", "transitive_verb"]
        )

        let presentation = LessonWordTypePresentation(subject: subject)

        XCTAssertEqual(presentation.id, "101-word-type")
        XCTAssertEqual(
            presentation.values,
            ["Godan Verb", "Intransitive Verb", "Transitive Verb"]
        )
        XCTAssertEqual(
            presentation.accessibilityValue,
            "Godan Verb, Intransitive Verb, Transitive Verb"
        )
    }

    func test_quizFeedbackPresentation_exposesAdaptiveSemanticStatusForEveryResult() {
        XCTAssertNil(LessonQuizFeedbackPresentation(feedback: .none))

        let correct = LessonQuizFeedbackPresentation(feedback: .correct)
        XCTAssertEqual(correct?.title, "Correct")
        XCTAssertEqual(correct?.detail, "Your answer was accepted.")
        XCTAssertEqual(correct?.systemImage, "checkmark.circle.fill")
        XCTAssertEqual(correct?.tone, .success)
        XCTAssertEqual(correct?.accessibilityLabel, "Correct. Your answer was accepted.")

        let final = LessonQuizFeedbackPresentation(feedback: .correct, continuingStartsAssignment: true)
        XCTAssertEqual(final?.accessibilityLabel, "Correct. Continue adds this item to your WaniKani reviews.")

        let incorrect = LessonQuizFeedbackPresentation(feedback: .incorrect("Ground"))
        XCTAssertEqual(incorrect?.title, "Incorrect")
        XCTAssertEqual(incorrect?.detail, "Expected: Ground. This question will return.")
        XCTAssertEqual(incorrect?.systemImage, "xmark.circle.fill")
        XCTAssertEqual(incorrect?.tone, .error)

        let unknownSaveFailure = LessonQuizFeedbackPresentation(
            feedback: .submissionFailed("Could not start assignment"),
            completionIntentState: .unknown
        )
        XCTAssertEqual(unknownSaveFailure?.title, "Progress not saved")
        XCTAssertEqual(
            unknownSaveFailure?.detail,
            "Could not start assignment. Your answer is preserved. "
                + "Check whether the lesson started before retrying."
        )
        XCTAssertEqual(unknownSaveFailure?.systemImage, "exclamationmark.triangle.fill")
        XCTAssertEqual(unknownSaveFailure?.tone, .error)

        let missingReason = LessonQuizFeedbackPresentation(feedback: .submissionFailed("  \n"))
        XCTAssertEqual(
            missingReason?.accessibilityLabel,
            "Progress not saved. Imiyomi couldn’t confirm the save. Your answer is preserved. "
                + "Check whether the lesson started before retrying."
        )

        let authorizedRetry = LessonQuizFeedbackPresentation(
            feedback: .submissionFailed("WaniKani confirmed this lesson was not started."),
            completionIntentState: .confirmedNotStarted
        )
        XCTAssertEqual(
            authorizedRetry?.detail,
            "WaniKani confirmed this lesson was not started. Your answer is preserved. "
                + "Retry Save will use the preserved answer and assignment."
        )
    }

    func test_subjectTypePresentation_whenKanaVocabulary_usesUserFacingName() {
        XCTAssertEqual(
            LessonSubjectTypePresentation.groupTitle(for: "kana_vocabulary"),
            "Kana Vocabulary"
        )
        XCTAssertEqual(
            LessonSubjectTypePresentation.itemTitle(for: "kana_vocabulary"),
            "Kana Vocabulary"
        )
        let subject = makeLessonQueueItem(
            assignmentID: 45,
            subjectID: 105,
            object: "kana_vocabulary",
            level: 2,
            meaning: "Usually"
        ).subject
        XCTAssertEqual(LessonSessionView.subjectTypeLabel(for: subject), "Kana Vocabulary")
    }

    func test_queueAccessibilityFocusPolicy_movesOnlyAcrossQueueStatusTransitions() {
        XCTAssertEqual(
            LessonQueueAccessibilityFocusPolicy.target(
                from: .idle,
                to: .loading,
                hasQueueFailure: false,
                canAcceptAnswerInput: false
            ),
            .queueStatus
        )
        XCTAssertEqual(
            LessonQueueAccessibilityFocusPolicy.target(
                from: .loading,
                to: .failed("Offline"),
                hasQueueFailure: true,
                canAcceptAnswerInput: false
            ),
            .queueStatus
        )
        XCTAssertEqual(
            LessonQueueAccessibilityFocusPolicy.target(
                from: .failed("Offline"),
                to: .studying,
                hasQueueFailure: false,
                canAcceptAnswerInput: false
            ),
            .studySubject
        )
        XCTAssertEqual(
            LessonQueueAccessibilityFocusPolicy.target(
                from: .quizzing,
                to: .quizzing,
                hasQueueFailure: false,
                canAcceptAnswerInput: true
            ),
            .none,
            "Ordinary quiz updates must not steal answer-field focus."
        )
    }

    func test_pronunciationOptions_whenEveryURLIsInvalid_omitsAudioAndNavigation() async throws {
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 4_602,
                subject: SubjectSnapshot(
                    id: 20_002,
                    object: "vocabulary",
                    characters: "学校",
                    slug: "school",
                    level: 1,
                    meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
                    readings: [ReadingSnapshot(reading: "がっこう", primary: true, acceptedAnswer: true)],
                    pronunciationAudios: [
                        "school.mp3",
                        "http://files.wanikani.com/school.mp3",
                        "https:///school.mp3",
                        "https://files.wanikani.com",
                        "file://remote.example/tmp/school.mp3",
                        "data:audio/mpeg;base64,AAAA"
                    ].map {
                        PronunciationAudio(url: $0, contentType: "audio/mpeg", metadata: nil)
                    }
                )
            )
        ]

        await sut.load()

        XCTAssertTrue(sut.pronunciationOptions.isEmpty)
        XCTAssertNil(sut.pronunciationAudioURL)
        XCTAssertFalse(
            LessonSessionView.studySections(
                for: try XCTUnwrap(sut.currentSubject),
                hasPronunciation: !sut.pronunciationOptions.isEmpty
            )
            .contains(where: { $0.id == "pronunciation" })
        )
    }

    func test_pronunciationOptions_localFileRequiresExplicitHermeticFixturePolicy() async throws {
        repository.studySettings = StudySettingsSnapshot(
            pronunciationVoicePreference: .preferFeminine,
            lessonAudioAutoplay: true,
            reviewAudioAutoplay: false,
            extraStudyAudioAutoplay: false,
            lessonBatchSize: 5,
            undoButtonEnabled: true,
            lastSyncDate: nil
        )
        repository.mockQueue = [
            LessonQueueItemSnapshot(
                assignmentID: 4_603,
                subject: SubjectSnapshot(
                    id: 20_003,
                    object: "vocabulary",
                    characters: "学校",
                    slug: "school",
                    level: 1,
                    meanings: [
                        MeaningSnapshot(
                            meaning: "School",
                            primary: true,
                            acceptedAnswer: true
                        )
                    ],
                    readings: [
                        ReadingSnapshot(
                            reading: "がっこう",
                            primary: true,
                            acceptedAnswer: true
                        )
                    ],
                    pronunciationAudios: [
                        makePronunciationAudio(
                            name: "Kyoko",
                            gender: "female",
                            actorID: 2,
                            sourceID: 12,
                            contentType: "audio/wav",
                            url: "file:///tmp/lesson-school.wav"
                        )
                    ]
                )
            )
        ]

        await sut.load()

        XCTAssertTrue(sut.pronunciationOptions.isEmpty)
        XCTAssertNil(sut.pronunciationAudioURL)
        XCTAssertFalse(
            LessonSessionView.studySections(
                for: try XCTUnwrap(sut.currentSubject),
                hasPronunciation: !sut.pronunciationOptions.isEmpty
            )
            .contains(where: { $0.id == "pronunciation" })
        )

        let fixtureViewModel = LessonSessionViewModel(
            repository: repository,
            studyMaterialRepository: studyMaterialRepository,
            pronunciationSelectionSeed: 0,
            pronunciationAssetPolicy: .hermeticFixture
        )
        await fixtureViewModel.load()

        XCTAssertEqual(
            fixtureViewModel.pronunciationOptions.map(\.audio.url),
            ["file:///tmp/lesson-school.wav"]
        )
        XCTAssertEqual(
            fixtureViewModel.pronunciationAudioURL?.absoluteString,
            "file:///tmp/lesson-school.wav"
        )
        XCTAssertTrue(
            LessonSessionView.studySections(
                for: try XCTUnwrap(fixtureViewModel.currentSubject),
                hasPronunciation: !fixtureViewModel.pronunciationOptions.isEmpty
            )
            .contains(where: { $0.id == "pronunciation" })
        )
    }

    func test_lessonAudioPlaybackPolicy_whenHidden_ignoresPrefetchAndStudyTransitions() {
        var sut = LessonAudioPlaybackPolicy()
        let audioURL = URL(string: "file:///tmp/lesson-hidden.wav")!

        XCTAssertEqual(sut.subjectDidChange(autoplayURL: audioURL), [])
        XCTAssertEqual(sut.didLeaveStudy(), [])
        XCTAssertEqual(sut.presentationDidDisappear(), [])
        XCTAssertEqual(sut.toggle(url: audioURL), [])
        XCTAssertEqual(sut.retry(url: audioURL), [])
    }

    func test_lessonAudioPlaybackPolicy_visibleLifecycle_scopesEveryTransition() {
        var sut = LessonAudioPlaybackPolicy()
        let firstURL = URL(string: "file:///tmp/lesson-first.wav")!
        let secondURL = URL(string: "file:///tmp/lesson-second.wav")!

        XCTAssertEqual(
            sut.presentationDidAppear(isSceneActive: true, autoplayURL: nil),
            [.stopOwnedPlayback]
        )
        XCTAssertEqual(
            sut.subjectDidChange(autoplayURL: firstURL),
            [.stopOwnedPlayback, .play(firstURL)]
        )
        XCTAssertEqual(
            sut.toggle(url: firstURL),
            [.toggle(firstURL)]
        )
        XCTAssertEqual(sut.retry(url: firstURL), [.play(firstURL)])
        XCTAssertEqual(sut.didLeaveStudy(), [.stopOwnedPlayback])
        XCTAssertEqual(sut.presentationDidDisappear(), [.stopOwnedPlayback])
        XCTAssertEqual(sut.subjectDidChange(autoplayURL: secondURL), [])
        XCTAssertEqual(
            sut.presentationDidAppear(isSceneActive: true, autoplayURL: secondURL),
            [.stopOwnedPlayback, .play(secondURL)]
        )
    }

    func test_lessonAudioPlaybackPolicy_whenSceneLosesActivity_stopsAndBlocksPlaybackUntilActive() {
        var sut = LessonAudioPlaybackPolicy()
        let firstURL = URL(string: "file:///tmp/lesson-first.wav")!
        let secondURL = URL(string: "file:///tmp/lesson-second.wav")!

        XCTAssertEqual(
            sut.presentationDidAppear(isSceneActive: true, autoplayURL: firstURL),
            [.stopOwnedPlayback, .play(firstURL)]
        )
        XCTAssertEqual(
            sut.sceneActivityDidChange(isActive: false),
            [.stopOwnedPlayback]
        )
        XCTAssertEqual(sut.sceneActivityDidChange(isActive: false), [])
        XCTAssertEqual(sut.subjectDidChange(autoplayURL: secondURL), [])
        XCTAssertEqual(sut.toggle(url: secondURL), [])
        XCTAssertEqual(sut.retry(url: secondURL), [])
        XCTAssertEqual(sut.sceneActivityDidChange(isActive: true), [])
        XCTAssertEqual(
            sut.toggle(url: secondURL),
            [.toggle(secondURL)]
        )
    }

    func test_lessonPronunciationVerificationScenario_exposesDistinctUnavailableAndFailureRecovery() {
        let unavailable = LessonPronunciationStatusPresentation(
            scenario: .unavailableUntilRetry
        )
        let failure = LessonPronunciationStatusPresentation(
            scenario: .playbackFailureUntilRetry
        )

        XCTAssertEqual(unavailable?.title, "Pronunciation unavailable")
        XCTAssertEqual(
            unavailable?.message,
            "This pronunciation recording is temporarily unavailable."
        )
        XCTAssertEqual(unavailable?.identifier, "lesson-pronunciation-unavailable")
        XCTAssertEqual(
            unavailable?.retryAccessibilityHint,
            "Checks whether pronunciation controls are available. This does not start playback."
        )
        XCTAssertEqual(failure?.title, "Pronunciation couldn’t be played")
        XCTAssertEqual(
            failure?.message,
            "The recording didn’t play. Your lesson position was not changed."
        )
        XCTAssertEqual(failure?.identifier, "lesson-pronunciation-playback-error")
        XCTAssertEqual(
            failure?.retryAccessibilityHint,
            "Tries to play this pronunciation again."
        )
        XCTAssertNil(LessonPronunciationStatusPresentation(scenario: .live))
    }

    func test_lessonPronunciationVerificationScenario_retryRevealsOrPlaysWithoutAutoplayingBlockedState() {
        let localURL = URL(fileURLWithPath: "/tmp/lesson-retry.wav")

        XCTAssertTrue(
            LessonPronunciationPresentationPolicy.showsSection(
                scenario: .unavailableUntilRetry,
                hasOptions: false
            )
        )
        XCTAssertFalse(
            LessonPronunciationPresentationPolicy.allowsPlayback(
                scenario: .unavailableUntilRetry
            )
        )
        XCTAssertEqual(
            LessonPronunciationVerificationScenario.unavailableUntilRetry.retryAction(
                preferredURL: localURL
            ),
            .revealAvailableControls
        )
        XCTAssertEqual(
            LessonPronunciationVerificationScenario.playbackFailureUntilRetry.retryAction(
                preferredURL: localURL
            ),
            .play(localURL)
        )
        XCTAssertEqual(
            LessonPronunciationVerificationScenario.playbackFailureUntilRetry.retryAction(
                preferredURL: nil
            ),
            .revealAvailableControls
        )
        XCTAssertFalse(
            LessonPronunciationPresentationPolicy.showsSection(
                scenario: .live,
                hasOptions: false
            )
        )
        XCTAssertTrue(
            LessonPronunciationPresentationPolicy.showsSection(
                scenario: .live,
                hasOptions: true
            )
        )
    }

    func test_lessonPronunciationRecoveryFocusPolicy_targetsRecoveredVoiceOrStableFallback() {
        let kyokoURL = URL(fileURLWithPath: "/tmp/lesson-kyoko.wav")
        let kenichiURL = URL(fileURLWithPath: "/tmp/lesson-kenichi.wav")
        let kyoko = LessonPronunciationOption(
            audio: makePronunciationAudio(
                name: "Kyoko",
                gender: "female",
                actorID: 2,
                sourceID: 12,
                description: "Tokyo accent, female",
                url: kyokoURL.absoluteString
            ),
            ordinal: 0
        )
        let kenichi = LessonPronunciationOption(
            audio: makePronunciationAudio(
                name: "Kenichi",
                gender: "male",
                actorID: 1,
                sourceID: 11,
                description: "Tokyo accent, male",
                url: kenichiURL.absoluteString
            ),
            ordinal: 1
        )

        XCTAssertEqual(
            LessonPronunciationRecoveryFocusPolicy.target(
                retryURL: kenichiURL,
                options: [kyoko, kenichi]
            ),
            .voice(kenichi.id)
        )
        XCTAssertEqual(
            LessonPronunciationRecoveryFocusPolicy.target(
                retryURL: nil,
                options: [kyoko, kenichi]
            ),
            .voice(kyoko.id)
        )
        XCTAssertEqual(
            LessonPronunciationRecoveryFocusPolicy.target(
                retryURL: kyokoURL,
                options: []
            ),
            .studySubject
        )
    }

    func test_lessonPronunciationPlaybackErrorPresentation_requiresOwnedAvailableURLAndRequestsFocus() throws {
        let availableURL = URL(fileURLWithPath: "/tmp/lesson-available.wav")
        let otherURL = URL(fileURLWithPath: "/tmp/lesson-other.wav")

        let match = try XCTUnwrap(
            LessonPronunciationPlaybackErrorPresentation.matching(
                message: "Playback failed.",
                owner: .lessons,
                failedURL: availableURL,
                availableURLs: [availableURL]
            )
        )

        XCTAssertEqual(match.failedURL, availableURL)
        XCTAssertEqual(match.status.message, "Playback failed.")
        XCTAssertTrue(
            LessonPronunciationAccessibilityPolicy.shouldFocus(playbackError: match)
        )
        XCTAssertFalse(
            LessonPronunciationAccessibilityPolicy.shouldFocus(playbackError: nil)
        )
        XCTAssertNil(
            LessonPronunciationPlaybackErrorPresentation.matching(
                message: "Playback failed.",
                owner: .extraStudy,
                failedURL: availableURL,
                availableURLs: [availableURL]
            )
        )
        XCTAssertNil(
            LessonPronunciationPlaybackErrorPresentation.matching(
                message: "Playback failed.",
                owner: .lessons,
                failedURL: otherURL,
                availableURLs: [availableURL]
            )
        )
        XCTAssertNil(
            LessonPronunciationPlaybackErrorPresentation.matching(
                message: nil,
                owner: .lessons,
                failedURL: availableURL,
                availableURLs: [availableURL]
            )
        )
    }

    func test_studySections_whenRelationshipFamiliesAreEmpty_omitsDeadNavigationTargets() {
        func subject(object: String) -> SubjectSnapshot {
            SubjectSnapshot(
                id: 1,
                object: object,
                characters: "校",
                slug: "school",
                level: 1,
                meanings: [MeaningSnapshot(
                    meaning: "School",
                    primary: true,
                    acceptedAnswer: true
                )],
                readings: []
            )
        }

        XCTAssertEqual(
            LessonSessionView.studySections(
                for: subject(object: "radical"),
                hasPronunciation: false
            ).map(\.id),
            ["name"]
        )
        XCTAssertEqual(
            LessonSessionView.studySections(
                for: subject(object: "kanji"),
                hasPronunciation: false
            ).map(\.id),
            ["meaning", "readings"]
        )
        XCTAssertEqual(
            LessonSessionView.studySections(
                for: subject(object: "vocabulary"),
                hasPronunciation: false
            ).map(\.id),
            ["meaning", "reading", "context"]
        )
    }

    private func makeLessonQueueItem(
        assignmentID: Int,
        subjectID: Int,
        object: String,
        level: Int,
        meaning: String,
        readings: [ReadingSnapshot] = [],
        lessonPosition: Int? = nil
    ) -> LessonQueueItemSnapshot {
        LessonQueueItemSnapshot(
            assignmentID: assignmentID,
            subject: SubjectSnapshot(
                id: subjectID,
                object: object,
                characters: meaning,
                slug: meaning.lowercased(),
                level: level,
                lessonPosition: lessonPosition,
                meanings: [MeaningSnapshot(meaning: meaning, primary: true, acceptedAnswer: true)],
                readings: readings
            )
        )
    }

    private func makeVocabularySubject(
        id: Int,
        contextSentences: [ContextSentence] = [],
        partsOfSpeech: [String] = []
    ) -> SubjectSnapshot {
        SubjectSnapshot(
            id: id,
            object: "vocabulary",
            characters: "学校",
            slug: "school",
            level: 1,
            meanings: [MeaningSnapshot(meaning: "School", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "がっこう", primary: true, acceptedAnswer: true)],
            contextSentences: contextSentences,
            partsOfSpeech: partsOfSpeech
        )
    }

    private func makePronunciationAudio(
        name: String,
        gender: String,
        actorID: Int,
        sourceID: Int,
        description: String = "Fixture voice",
        contentType: String = "audio/wav",
        url: String
    ) -> PronunciationAudio {
        PronunciationAudio(
            url: url,
            contentType: contentType,
            metadata: AudioMetadata(
                gender: gender,
                sourceID: sourceID,
                pronunciation: "がっこう",
                voiceActorID: actorID,
                voiceActorName: name,
                voiceDescription: description
            )
        )
    }

}
