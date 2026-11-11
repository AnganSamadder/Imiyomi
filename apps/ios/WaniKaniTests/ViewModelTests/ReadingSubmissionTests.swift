import Foundation
import SwiftUI
import Testing
import UIKit
import WaniKaniCore
@testable import WaniKani

@MainActor
struct ReadingSubmissionTests {
    private let repository = MockReviewSessionRepository()
    private let subjects = MockSubjectDetailRepository()
    private let materials = MockStudyMaterialRepository()
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    @Test(arguments: ["onyomi", "kunyomi"], [
        ("shin", "しん"), ("shinn", "しん"), ("gen", "げん"), ("nn", "ん"),
        ("kanpai", "かんぱい"), ("onnna", "おんな"), ("nya", "にゃ"),
        ("gakkou", "がっこう"), ("しn", "しん"), ("シn", "しん")
    ])
    func typedReadingFeedbackHistoryAndRelaunchAgree(type: String, example: (String, String)) async throws {
        let sut = makeSUT(type: type, reading: example.1)
        await sut.load()
        try #require(sut.prompt?.questionType == .reading)
        let script: RomajiKanaConverter.KanaScript = type == "onyomi" ? .katakana : .hiragana
        let draft = typeIntoField(example.0, script: script)
        let expected = RomajiKanaConverter.convert(draft, targetScript: script)
        sut.userAnswer = draft
        await sut.submitCurrentAnswer()
        try #require(sut.phase == .feedback)
        #expect(sut.lastAnswerCorrect == true)
        #expect(sut.userAnswer == expected)
        #expect(sut.attemptHistory.last?.userAnswer == expected)
        #expect(repository.reviewSessionSnapshot?.userAnswer == expected)
        #expect(repository.reviewSessionSnapshot?.attemptHistory.last?.userAnswer == expected)
        #expect(repository.submitReviewCalls.isEmpty)
        let restored = makeSUT(type: type, reading: example.1)
        await restored.load()
        #expect(restored.phase == .feedback)
        #expect(restored.userAnswer == expected)
        #expect(restored.attemptHistory.last?.userAnswer == expected)
        await restored.undo()
        #expect(restored.phase == .answering)
        #expect(restored.userAnswer.isEmpty)
        #expect(restored.attemptHistory.isEmpty)
        #expect(restored.remainingQuestionCount == 1)
    }

    @Test(arguments: [
        PastedReading(input: "SHIN", reading: "しん", expected: "シン"),
        PastedReading(input: "shinn", reading: "しん", expected: "シン"),
        PastedReading(input: "シn", reading: "しん", expected: "シン"),
        PastedReading(input: "シン", reading: "しん", expected: "シン"),
        PastedReading(input: "nn", reading: "ん", expected: "ン"),
        PastedReading(input: "nnn", reading: "んん", expected: "ンン")
    ])
    func pastedReadingFinalizesOnce(example: PastedReading) async throws {
        let sut = makeSUT(reading: example.reading)
        await sut.load()
        let bridge = RomajiTextField(text: Binding(get: { sut.userAnswer }, set: { sut.userAnswer = $0 }),
                                    placeholder: "Reading", targetScript: .katakana, onDismiss: {})
        let field = UITextField()
        _ = bridge.makeCoordinator().textField(field, shouldChangeCharactersIn: NSRange(location: 0, length: 0),
                                               replacementString: example.input)
        await sut.submitCurrentAnswer()
        #expect(sut.lastAnswerCorrect == true)
        #expect(sut.userAnswer == example.expected)
        #expect(sut.attemptHistory.last?.userAnswer == example.expected)
    }

    @Test func incorrectReadingAlsoFinalizesTrailingN() async throws {
        let sut = makeSUT()
        await sut.load()
        sut.userAnswer = "カn"
        await sut.submitCurrentAnswer()
        #expect(sut.lastAnswerCorrect == false)
        #expect(sut.userAnswer == "カン")
        #expect(sut.attemptHistory.last?.userAnswer == "カン")
    }

    @Test(arguments: ["ny", "sh", "っt", "スn"])
    func correctionKeepsEditableDraftWithoutGrading(draft: String) async throws {
        let sut = makeSUT(meaning: "Sun")
        await sut.load()
        sut.userAnswer = draft
        await sut.submitCurrentAnswer()
        #expect(sut.phase == .answering)
        #expect(sut.lastAnswerCorrect == nil)
        #expect(sut.userAnswer == draft)
        #expect(sut.attemptHistory.isEmpty)
        #expect(sut.answerFeedbackHint != nil)
        #expect(repository.submitReviewCalls.isEmpty)
    }

    @Test(arguments: [false, true])
    func failedSaveRetainsAnswerAndRetryGradesOnce(atomicFailure: Bool) async throws {
        let sut = makeSUT()
        await sut.load()
        let failure = NSError(domain: "ReadingSubmissionTests", code: 1)
        if atomicFailure {
            repository.persistReviewAnswerError = failure
        } else {
            repository.saveReviewSessionError = failure
        }
        sut.userAnswer = "シn"
        await sut.submitCurrentAnswer()
        #expect(sut.phase == .answering)
        #expect(sut.submissionError != nil)
        #expect(sut.attemptHistory.isEmpty)
        #expect(repository.submitReviewCalls.isEmpty)
        repository.saveReviewSessionError = nil
        repository.persistReviewAnswerError = nil
        await sut.submitCurrentAnswer()
        #expect(sut.phase == .feedback)
        #expect(sut.userAnswer == "シン")
        #expect(sut.attemptHistory.count == 1)
    }

    @Test func meaningAnswerStaysUnconverted() async throws {
        let sut = makeSUT(meaning: "Sun", readingPending: false)
        await sut.load()
        try #require(sut.prompt?.questionType == .meaning)
        sut.userAnswer = "Sun"
        await sut.submitCurrentAnswer()
        #expect(sut.lastAnswerCorrect == true)
        #expect(sut.userAnswer == "Sun")
        #expect(sut.attemptHistory.last?.userAnswer == "Sun")
    }

    private func typeIntoField(_ input: String, script: RomajiKanaConverter.KanaScript) -> String {
        var draft = ""
        let bridge = RomajiTextField(text: Binding(get: { draft }, set: { draft = $0 }),
                                    placeholder: "Reading", targetScript: script, onDismiss: {})
        let coordinator = bridge.makeCoordinator()
        let field = UITextField()
        for character in input {
            _ = coordinator.textField(field, shouldChangeCharactersIn: NSRange(location: draft.utf16.count, length: 0),
                                      replacementString: String(character))
        }
        #expect(field.text == draft)
        return draft
    }

    private func makeSUT(type: String = "onyomi", reading: String = "しん", meaning: String = "Body",
                         readingPending: Bool = true) -> ReviewSessionViewModel {
        repository.mockAssignments = [AssignmentSnapshot(
            id: 51, subjectID: 151, subjectType: .kanji, srsStage: 1, availableAt: now,
            unlockedAt: now, startedAt: now, passedAt: nil, burnedAt: nil, hidden: false
        )]
        subjects.subjectsByID[151] = SubjectSnapshot(
            id: 151, object: "kanji", characters: "身", slug: "body", level: 1,
            meanings: [MeaningSnapshot(meaning: meaning, primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: reading, primary: true, acceptedAnswer: true, type: type)]
        )
        if repository.reviewSessionSnapshot == nil {
            repository.pendingReviews[51] = PendingReviewSnapshot(
                assignmentID: 51, subjectID: 151, subjectType: "kanji", hasReadings: true,
                meaningCompleted: readingPending, readingCompleted: !readingPending,
                incorrectMeaningAnswers: 0, incorrectReadingAnswers: 0, updatedAt: now
            )
        }
        return ReviewSessionViewModel(reviewSessionRepository: repository, subjectDetailRepository: subjects,
                                      subjectRelationsRepository: MockSubjectRelationsRepository(),
                                      studyMaterialRepository: materials, reviewTTL: 0,
                                      shufflesInitialQueue: false, now: { now })
    }
}

@MainActor
struct OtherStudyReadingSubmissionTests {
    @Test(arguments: ["onyomi", "kunyomi"], [true, false])
    func lessonFeedbackAndRelaunchFinalizeReading(type: String, correct: Bool) async throws {
        let repository = MockLessonSessionRepository()
        repository.mockQueue = [LessonQueueItemSnapshot(assignmentID: 51, subject: subject(type: type))]
        let sut = LessonSessionViewModel(repository: repository, studyMaterialRepository: MockStudyMaterialRepository())
        await sut.load()
        await sut.startQuiz()
        sut.userAnswer = "Body"
        await sut.submitCurrentAnswer()
        await sut.continueAfterCorrectAnswer()
        try #require(sut.questionLabel == "Reading")
        let prefix = type == "onyomi" ? (correct ? "シ" : "カ") : (correct ? "し" : "か")
        let expected = prefix + (type == "onyomi" ? "ン" : "ん")
        sut.userAnswer = prefix + "n"
        await sut.submitCurrentAnswer()
        #expect(sut.userAnswer == expected)
        #expect(correct ? sut.feedback == .correct : sut.feedback == .incorrect("しん"))
        #expect((correct ? repository.lessonSession?.gradedCorrectAnswer?.submittedAnswer
                 : repository.lessonSession?.gradedIncorrectAnswer?.submittedAnswer) == expected)
        let restored = LessonSessionViewModel(
            repository: repository, studyMaterialRepository: MockStudyMaterialRepository()
        )
        await restored.load()
        #expect(restored.userAnswer == expected)
        #expect(restored.feedback == sut.feedback)
        #expect(repository.completedLessonAssignmentIDs.isEmpty)
    }

    @Test(arguments: ["onyomi", "kunyomi"], [true, false])
    func extraStudyFeedbackAndRelaunchFinalizeReading(type: String, correct: Bool) async throws {
        let repository = ReadingExtraStudyRepository(subject: subject(type: type))
        let store = ReadingExtraStudyStore()
        let sut = ExtraStudyViewModel(repository: repository, sessionStore: store)
        await sut.load()
        sut.start(mode: .recentMistakes)
        sut.userAnswer = "Body"
        sut.submitAnswer()
        sut.continueAfterFeedback()
        try #require(sut.questionType == .reading)
        let prefix = type == "onyomi" ? (correct ? "シ" : "カ") : (correct ? "し" : "か")
        let expected = prefix + (type == "onyomi" ? "ン" : "ん")
        sut.userAnswer = prefix + "n"
        sut.submitAnswer()
        #expect(sut.userAnswer == expected)
        #expect(correct ? sut.feedback == .correct : sut.feedback == .incorrect(expected: "しん"))
        #expect(store.session?.userAnswer == expected)
        let restored = ExtraStudyViewModel(repository: repository, sessionStore: store)
        await restored.load()
        #expect(restored.userAnswer == expected)
        #expect(restored.feedback == sut.feedback)
    }

    private func subject(type: String) -> SubjectSnapshot {
        SubjectSnapshot(id: 151, object: "kanji", characters: "身", slug: "body", level: 1,
                        meanings: [MeaningSnapshot(meaning: "Body", primary: true, acceptedAnswer: true)],
                        readings: [ReadingSnapshot(reading: "しん", primary: true, acceptedAnswer: true, type: type)])
    }
}

private struct ReadingExtraStudyRepository: ExtraStudyRepositoryProtocol {
    let subject: SubjectSnapshot
    func fetchExtraStudy(now: Date) async throws -> ExtraStudySnapshot {
        ExtraStudySnapshot(recentLessons: [], recentMistakes: [subject], burnedItems: [])
    }
}

@MainActor
private final class ReadingExtraStudyStore: ExtraStudySessionStoring {
    var session: ExtraStudySessionSnapshot?
    func loadSession() -> ExtraStudySessionSnapshot? { session }
    func saveSession(_ session: ExtraStudySessionSnapshot) { self.session = session }
    func clearSession() { session = nil }
}

struct PastedReading: Sendable {
    let input: String
    let reading: String
    let expected: String
}
