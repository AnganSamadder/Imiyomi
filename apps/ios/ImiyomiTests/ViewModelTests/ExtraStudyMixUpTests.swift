import Foundation
import Testing
@testable import WaniKani
@testable import WaniKaniCore

struct ExtraStudyMixUpTests {
    private let part = subject(10, "部", "Part", "ぶ", auxiliary: [.init(meaning: "Club", type: "whitelist")])
    private let roof = subject(11, "屋", "Roof", "おく")

    @Test func exactMeaningsRespectGradingPrecedenceAndKeepAmbiguousItemsDistinct() throws {
        let blocked = subject(12, "家", "Home", "いえ", auxiliary: [.init(meaning: "Roof", type: "blacklist")])
        let alternate = subject(13, "屋根", "Rooftop", "やね", auxiliary: [.init(meaning: "Roof", type: "whitelist")])
        var locked = subject(14, "上", "Roof", "うえ")
        locked.catalogState = .inLessons
        let query = ExtraStudyMixUp(prompt: part, answer: "  ROOF. ", kind: .meaning)
        let catalog = [part, locked, alternate, blocked, roof, roof]
        let result = try query.find(in: catalog, synonyms: [12: ["Roof"]])
        guard case let .matches(_, alternatives) = result else {
            Issue.record("Expected the two distinct learned items accepting Roof")
            return
        }
        #expect(alternatives.map(\.id) == [11, 13])
        #expect(alternatives.map(\.answer) == ["Roof", "Roof"])
        guard case .belongsToPrompt = try query.find(in: catalog, synonyms: [10: ["roof"]]),
              case .belongsToPrompt = try ExtraStudyMixUp(prompt: part, answer: "club", kind: .meaning)
                .find(in: [roof], synonyms: [11: ["club"]]),
              case .noMatch = try ExtraStudyMixUp(prompt: part, answer: "rooff", kind: .meaning).find(in: catalog),
              case .noMatch = try ExtraStudyMixUp(prompt: part, answer: "おく", kind: .meaning).find(in: catalog)
        else { Issue.record("An accepted answer, spelling approximation or other side became a mix-up"); return }
    }

    @Test func personalSynonymsIdentifyThePairWithoutChangingEitherGrade() throws {
        let query = ExtraStudyMixUp(prompt: part, answer: "ceiling", kind: .meaning)
        let synonyms = [part.id: ["Section"], roof.id: ["Ceiling"]]
        guard case let .matches(original, matches) = try query.find(in: [part, roof], synonyms: synonyms) else {
            Issue.record("A cached synonym should still identify a learned item")
            return
        }
        let match = try #require(matches.first)
        #expect(match.matchedSynonym == "Ceiling")
        #expect(match.answer == "Roof")
        var quiz = ExtraStudyMixUp.Quiz(prompt: original, match: match, query: query)
        for (synonym, accepted) in [("ceiling", "roof"), ("section", "club")] {
            quiz.submit(synonym)
            #expect(quiz.feedback == .incorrect)
            quiz.advance()
            quiz.submit(accepted)
            #expect(quiz.feedback?.isCorrect == true)
            quiz.advance()
        }
        #expect(quiz.completed == 2)
    }

    @Test func exactSpellingAppliesToLookupAndBothPracticeQuestions() throws {
        let near = subject(16, "港", "Port", "みなと")
        let normal = ExtraStudyMixUp(prompt: part, answer: "port", kind: .meaning)
        guard case .belongsToPrompt = try normal.find(in: [near]) else {
            Issue.record("The default grader accepts a one-letter typo")
            return
        }
        let strict = ExtraStudyMixUp(prompt: part, answer: "port", kind: .meaning, requiresExactSpelling: true)
        guard case let .matches(original, matches) = try strict.find(in: [near]) else {
            Issue.record("An exact match should remain discoverable when spelling tolerance is off")
            return
        }
        let match = try #require(matches.first)
        var quiz = ExtraStudyMixUp.Quiz(prompt: original, match: match, query: strict)
        quiz.submit("part")
        #expect(quiz.feedback == .incorrect)
        quiz.advance()
        quiz.submit("port")
        quiz.advance()
        quiz.submit("port")
        #expect(quiz.feedback == .incorrect)
        quiz.advance()
        quiz.submit("club")
        quiz.advance()
        #expect(quiz.completed == 2)

        var tolerant = ExtraStudyMixUp.Quiz(prompt: original, match: match, query: normal)
        tolerant.submit("part")
        #expect(tolerant.feedback == .meaningWithTypo)
    }

    @Test func rejectedAndAlternateReadingsNeverBecomePracticePairs() throws {
        let alternate = SubjectSnapshot(
            id: 15, object: "kanji", characters: "奥", slug: "interior", level: 2,
            meanings: [.init(meaning: "Interior", primary: true, acceptedAnswer: true)],
            readings: [
                .init(reading: "おう", primary: true, acceptedAnswer: true),
                .init(reading: "おく", primary: false, acceptedAnswer: false)
            ]
        )
        let rejected = ExtraStudyMixUp(prompt: part, answer: "おく", kind: .reading)
        let knownAlternate = ExtraStudyMixUp(prompt: alternate, answer: "おく", kind: .reading)
        guard case .noMatch = try rejected.find(in: [alternate], synonyms: [15: ["おく"]]),
              case .belongsToPrompt = try knownAlternate.find(in: [roof]) else {
            Issue.record("A rejected reading or a guidance answer started a quiz")
            return
        }
    }

    @Test func readingQuizAcceptsKanaAndRetriesOnlyTheFailedSide() throws {
        let query = ExtraStudyMixUp(prompt: part, answer: "オク", kind: .reading)
        guard case let .matches(original, matches) = try query.find(in: [part, roof]) else {
            Issue.record("Katakana should match the accepted hiragana reading")
            return
        }
        let match = try #require(matches.first)
        var quiz = ExtraStudyMixUp.Quiz(prompt: original, match: match, query: query)
        quiz.submit("roof")
        #expect(quiz.feedback == .meaningEnteredForReading)
        quiz.submit("おく")
        quiz.advance()
        #expect(quiz.completed == 0)
        #expect(quiz.current.id == roof.id)
        quiz.submit("おく")
        quiz.advance()
        #expect(quiz.completed == 1)
        #expect(quiz.current.id == part.id)
        quiz.submit("ブ")
        quiz.advance()
        quiz.submit("ブ")
        quiz.advance()
        #expect(quiz.completed == 2)
        #expect(quiz.feedback == nil)
    }

    @MainActor
    @Test func practicePreservesSavedFeedbackAndRevokesLookupAfterRetry() async throws {
        let store = MixUpStore()
        let repository = MixUpRepository(items: [part, roof])
        let study = ExtraStudyViewModel(repository: repository, sessionStore: store)
        await study.load()
        study.start(mode: .recentLessons)
        study.userAnswer = "roof"
        #expect(study.mixUpQuery == nil)
        study.submitAnswer()
        let query = try #require(study.mixUpQuery)
        let saved = try #require(store.session)
        let writes = store.writes
        guard case let .matches(original, matches) = try await study.findMixUp(query) else {
            Issue.record("Expected a pair")
            return
        }
        let match = try #require(matches.first)
        var quiz = ExtraStudyMixUp.Quiz(prompt: original, match: match, query: query)
        for answer in ["part", "roof", "part"] {
            quiz.submit(answer)
            quiz.advance()
        }
        #expect(quiz.completed == 2)
        #expect(store.writes == writes)
        #expect(store.session == saved)
        #expect(study.completedQuestionCount == 0)
        let restored = ExtraStudyViewModel(repository: repository, sessionStore: store)
        await restored.load()
        #expect(restored.mixUpQuery == query)
        #expect(restored.feedback == .incorrect(expected: "Part"))
        restored.continueAfterFeedback()
        #expect(restored.mixUpQuery == nil)
        await #expect(throws: CancellationError.self) { try await restored.findMixUp(query) }
        restored.userAnswer = "club"
        restored.submitAnswer()
        #expect(restored.feedback == .correct)
        #expect(restored.mixUpQuery == nil)
        restored.continueAfterFeedback()
        restored.userAnswer = "オク"
        restored.submitAnswer()
        #expect(restored.mixUpQuery?.kind == .reading)
    }
}

private func subject(
    _ id: Int, _ text: String, _ meaning: String, _ reading: String, auxiliary: [AuxiliaryMeaning] = []
) -> SubjectSnapshot {
    SubjectSnapshot(
        id: id, object: "kanji", characters: text, slug: meaning, level: 1,
        meanings: [.init(meaning: meaning, primary: true, acceptedAnswer: true)],
        readings: [.init(reading: reading, primary: true, acceptedAnswer: true)],
        auxiliaryMeanings: auxiliary
    )
}

private struct MixUpRepository: ExtraStudyRepositoryProtocol {
    let items: [SubjectSnapshot]

    func fetchExtraStudy(now: Date) async throws -> ExtraStudySnapshot {
        ExtraStudySnapshot(recentLessons: items, recentMistakes: [], burnedItems: [])
    }
}

@MainActor
private final class MixUpStore: ExtraStudySessionStoring {
    var session: ExtraStudySessionSnapshot?
    var writes = 0

    func loadSession() -> ExtraStudySessionSnapshot? { session }
    func saveSession(_ session: ExtraStudySessionSnapshot) {
        self.session = session
        writes += 1
    }
    func clearSession() { session = nil }
}
