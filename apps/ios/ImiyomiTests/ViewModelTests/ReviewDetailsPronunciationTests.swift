import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct ReviewDetailsPronunciationTests {
    @Test(arguments: [false, true], [false, true])
    func test_detailsAudio_meaningAndReadingFeedback_allowsManualAudioWithoutChangingAutoplay(
        readingQuestion: Bool,
        correctAnswer: Bool
    ) async throws {
        let questionType: ReviewSessionViewModel.QuestionType = readingQuestion ? .reading : .meaning
        let context = Context(questionType: questionType)
        let viewModel = context.makeViewModel()
        await viewModel.load()
        try #require(viewModel.prompt?.questionType == questionType)
        #expect(viewModel.isDetailsPronunciationAudioAvailable == false)

        viewModel.userAnswer = correctAnswer
            ? (readingQuestion ? "へや" : "Room")
            : (readingQuestion ? "ほか" : "unrelated")
        await viewModel.submitCurrentAnswer()

        try #require(viewModel.phase == .feedback)
        #expect(viewModel.lastAnswerCorrect == correctAnswer)
        #expect(viewModel.isDetailsPronunciationAudioAvailable)
        #expect(viewModel.shouldAutoplayAudio)
        #expect(viewModel.isPronunciationAudioAvailable == (readingQuestion && correctAnswer))
        #expect((viewModel.pronunciationAudioURL != nil) == (readingQuestion && correctAnswer))
    }

    @Test(arguments: [false, true])
    func test_detailsAudio_missingOrUnsupportedRecordings_keepsAudioHidden(unsupportedOnly: Bool) async throws {
        let audios = unsupportedOnly
            ? [PronunciationAudio(url: "file:///tmp/review-room.ogg", contentType: "audio/ogg")]
            : []
        let context = Context(audios: audios)
        let viewModel = context.makeViewModel()
        await viewModel.load()
        viewModel.userAnswer = "Room"
        await viewModel.submitCurrentAnswer()

        try #require(viewModel.phase == .feedback)
        #expect(viewModel.isDetailsPronunciationAudioAvailable == false)
    }

    @Test
    func test_detailsAudio_rateLimitedSession_keepsPresentationEffectsBlocked() async throws {
        let context = Context()
        let viewModel = context.makeViewModel()
        await viewModel.load()
        viewModel.userAnswer = "Room"
        await viewModel.submitCurrentAnswer()
        try #require(viewModel.isDetailsPronunciationAudioAvailable)
        context.repository.error = NetworkError.rateLimited(retryAfter: 3)

        await viewModel.load()

        #expect(viewModel.retrySecondsRemaining(at: context.now) == 3)
        #expect(viewModel.presentationEffectsAllowed == false)
        #expect(viewModel.isDetailsPronunciationAudioAvailable == false)
    }

    @MainActor
    private struct Context {
        let now = Date(timeIntervalSince1970: 4_500)
        let repository = MockReviewSessionRepository()
        let subjects = MockSubjectDetailRepository()
        let relations = MockSubjectRelationsRepository()
        let materials = MockStudyMaterialRepository()

        init(
            questionType: ReviewSessionViewModel.QuestionType = .meaning,
            audios: [PronunciationAudio] = [
                PronunciationAudio(url: "file:///tmp/review-room.wav", contentType: "audio/wav")
            ]
        ) {
            let assignment = AssignmentSnapshot(
                id: 4_501, subjectID: 4_502, subjectType: .vocabulary, srsStage: 1,
                availableAt: now, unlockedAt: now, startedAt: now,
                passedAt: nil, burnedAt: nil, hidden: false
            )
            let subject = SubjectSnapshot(
                id: assignment.subjectID, object: "vocabulary", characters: "部屋",
                slug: "room", level: 1,
                meanings: [MeaningSnapshot(meaning: "Room", primary: true, acceptedAnswer: true)],
                readings: [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)],
                pronunciationAudios: audios
            )
            repository.mockAssignments = [assignment]
            repository.pendingReviews[assignment.id] = PendingReviewSnapshot(
                assignmentID: assignment.id, subjectID: subject.id, subjectType: "vocabulary",
                hasReadings: true, meaningCompleted: questionType == .reading,
                readingCompleted: questionType == .meaning,
                incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, updatedAt: now
            )
            subjects.subjectsByID[subject.id] = subject
            relations.subjectsByID[subject.id] = subject
        }

        func makeViewModel() -> ReviewSessionViewModel {
            let settings = MockStudySettingsRepository(settings: StudySettingsSnapshot(
                pronunciationVoicePreference: .random, lessonAudioAutoplay: false,
                reviewAudioAutoplay: true, extraStudyAudioAutoplay: false,
                lessonBatchSize: 5, undoButtonEnabled: true, lastSyncDate: nil
            ))
            return ReviewSessionViewModel(
                reviewSessionRepository: repository, subjectDetailRepository: subjects,
                subjectRelationsRepository: relations, studyMaterialRepository: materials,
                settingsRepository: settings, reviewTTL: 5, now: { self.now }
            )
        }
    }
}

@MainActor
struct SubjectEnrichmentNavigationTests {
    @Test func cancelledRequestCanRetryBeforeOldProviderReturns() async {
        let provider = NavigationHeldEnrichmentProvider()
        let model = SubjectEnrichmentViewModel()
        let subject = makeSubject()
        let old = Task { await model.load(subject: subject, provider: provider) }
        await provider.waitForRequest(1)
        old.cancel()
        let replacement = Task { await model.load(subject: subject, provider: provider) }
        await provider.waitForRequest(2)
        provider.complete(2, svg: "replacement")
        await replacement.value
        #expect(model.values[151]?.strokeOrderSVG == "replacement")
        provider.complete(1, svg: "stale")
        await old.value
        #expect(model.values[151]?.strokeOrderSVG == "replacement")
    }

    @Test func cancelledEmptyResultDoesNotSuppressReturnRetry() async {
        let provider = NavigationHeldEnrichmentProvider()
        let model = SubjectEnrichmentViewModel()
        let subject = makeSubject()
        let old = Task { await model.load(subject: subject, provider: provider) }
        await provider.waitForRequest(1)
        old.cancel()
        provider.complete(1, svg: nil)
        await old.value
        #expect(model.values[151] == nil)
        let retry = Task { await model.load(subject: subject, provider: provider) }
        await provider.waitForRequest(2)
        provider.complete(2, svg: "retried")
        await retry.value
        #expect(model.values[151]?.strokeOrderSVG == "retried")
    }

    @Test func revokedPresentationDoesNotPublishEnrichment() async {
        let provider = NavigationHeldEnrichmentProvider()
        let model = SubjectEnrichmentViewModel()
        let subject = makeSubject()
        var allowed = true
        let request = Task { await model.load(subject: subject, provider: provider, isAllowed: { allowed }) }
        await provider.waitForRequest(1)
        allowed = false
        provider.complete(1, svg: "revoked")
        await request.value
        #expect(model.values[151] == nil)
    }

    private func makeSubject() -> SubjectSnapshot {
        SubjectSnapshot(
            id: 151, object: "kanji", characters: "所", slug: "place", level: 3,
            meanings: [MeaningSnapshot(meaning: "Place", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "ところ", primary: true, acceptedAnswer: true)]
        )
    }

}

@MainActor
private final class NavigationHeldEnrichmentProvider: LinguisticEnrichmentProviding {
    private var requests: [Int: CheckedContinuation<EnrichedDetail, Never>] = [:]
    private var waiters: [Int: CheckedContinuation<Void, Never>] = [:]
    private var requestCount = 0

    func waitForRequest(_ number: Int) async {
        if requests[number] == nil { await withCheckedContinuation { waiters[number] = $0 } }
    }

    func complete(_ number: Int, svg: String?) {
        requests.removeValue(forKey: number)?.resume(returning: EnrichedDetail(pitchPatterns: [], strokeOrderSVG: svg))
    }

    func enrich(subject: SubjectSnapshot) async -> EnrichedDetail {
        requestCount += 1
        let number = requestCount
        return await withCheckedContinuation { continuation in
            requests[number] = continuation
            waiters.removeValue(forKey: number)?.resume()
        }
    }
}
