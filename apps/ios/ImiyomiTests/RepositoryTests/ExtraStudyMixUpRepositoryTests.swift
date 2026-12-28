import Foundation
import SwiftData
import Testing
@testable import WaniKaniCore

@MainActor
struct ExtraStudyMixUpRepositoryTests {
    @Test func readsOnlyLearnedVisibleItemsAndRefusesAReplacedAccount() async throws {
        let store = PersistenceManager(inMemory: true)
        try store.saveUserOrThrow(user("first"))
        for id in 1...6 {
            let assignment = Assignment(
                id: id, object: "assignment", url: "", dataUpdatedAt: nil,
                data: AssignmentData(
                    createdAt: .now, subjectID: id, subjectType: .kanji,
                    srsStage: id == 1 ? 2 : 6, startedAt: id == 3 ? nil : .now, hidden: id == 4
                )
            )
            store.context.insert(PersistentAssignment(from: assignment))
            let text = ["部", "屋", "山", "川", "空", "海"][id - 1]
            store.context.insert(PersistentSubject(
                id: id, object: "kanji", url: "", dataUpdatedAt: nil, level: id == 5 ? 4 : 1,
                slug: text, documentURL: "", hiddenAt: id == 6 ? .now : nil, characters: text,
                meanings: [.init(meaning: id == 1 ? "Part" : "Roof", primary: true, acceptedAnswer: true)],
                readings: [], meaningMnemonic: nil, meaningHint: nil, readingMnemonic: nil, readingHint: nil
            ))
        }
        store.context.insert(PersistentStudyMaterial(
            subjectID: 2, meaningNote: nil, readingNote: nil, meaningSynonyms: ["Rooftop"]
        ))
        try store.save()
        let repository = ExtraStudyRepository(persistenceManager: store)
        let queues = try await repository.fetchExtraStudy(now: .now)
        let prompt = try #require(queues.recentLessons.first)
        #expect(queues.recentLessons.map(\.id) == [1])
        for answer in ["Roof", "Rooftop"] {
            let query = ExtraStudyMixUp(prompt: prompt, answer: answer, kind: .meaning)
            guard case let .matches(_, matches) = try await repository.findMixUp(query, in: queues) else {
                Issue.record("Missing an accessible learned item outside Extra Study queues")
                return
            }
            #expect(matches.map(\.id) == [2])
            #expect(matches.first?.answer == answer)
        }
        try store.saveUserOrThrow(user("second"))
        let stale = ExtraStudyMixUp(prompt: prompt, answer: "Roof", kind: .meaning)
        await #expect(throws: ExtraStudyReadError.persistenceUnavailable) {
            try await repository.findMixUp(stale, in: queues)
        }
    }

    private func user(_ id: String) -> User {
        User(
            id: id, username: id, level: 4, profileURL: "", startedAt: .now,
            subscription: Subscription(active: false, type: .free, maxLevelGranted: 3),
            preferences: Preferences(
                defaultVoiceActorID: 1, lessonsAutoplayAudio: false, lessonsBatchSize: 3,
                lessonsPresentationOrder: "ascending", reviewsAutoplayAudio: false, reviewsDisplaySRSIndicator: true,
                extraStudyAutoplayAudio: false, reviewsPresentationOrder: "random"
            )
        )
    }
}
