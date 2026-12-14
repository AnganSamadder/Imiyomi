import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
@Suite("Extra Study saved-session projection")
private struct ExtraStudySavedSessionProjectionTests {
    @Test("Saved-session projection keeps the original queue denominator")
    func test_savedSessionProjection_whenActive_keepsOriginalQueueDenominator() throws {
        let embeddedSubjects = [
            Self.projectionSubject(id: 701, requiresReading: false),
            Self.projectionSubject(id: 702, requiresReading: true),
            Self.projectionSubject(id: 703, requiresReading: false)
        ]
        let active = ExtraStudySessionSnapshot(
            phase: .active,
            modeRawValue: ExtraStudyMode.recentLessons.rawValue,
            queueSubjectIDs: [701, 702, 703],
            queueSubjects: embeddedSubjects,
            currentIndex: 1,
            questionType: .reading,
            feedback: .correct,
            userAnswer: "へや",
            completedQuestionCount: 3,
            completedSubjectCount: 1
        )

        let projection = try #require(active.savedSessionProjection)

        #expect(projection.mode == .recentLessons)
        #expect(projection.remainingSubjectCount == 2)
        #expect(projection.originalSubjectCount == 3)
        #expect(projection.progressText == "2 of 3 items left")
        #expect(projection.isCompleted == false)
    }

    @Test("Completed saved-session projection reports zero remaining")
    func test_savedSessionProjection_whenCompleted_reportsZeroRemaining() throws {
        let embeddedSubjects = [
            Self.projectionSubject(id: 711, requiresReading: false),
            Self.projectionSubject(id: 712, requiresReading: false)
        ]
        let completed = ExtraStudySessionSnapshot(
            phase: .completed,
            modeRawValue: ExtraStudyMode.burnedItems.rawValue,
            queueSubjectIDs: [711, 712],
            queueSubjects: embeddedSubjects,
            currentIndex: 2,
            questionType: .meaning,
            feedback: .none,
            userAnswer: "",
            completedQuestionCount: 2,
            completedSubjectCount: 2
        )

        let projection = try #require(completed.savedSessionProjection)

        #expect(projection.mode == .burnedItems)
        #expect(projection.remainingSubjectCount == 0)
        #expect(projection.originalSubjectCount == 2)
        #expect(projection.progressText == "0 of 2 items left")
        #expect(projection.isCompleted)
    }

    @Test("Saved-session projection rejects contradictory progress")
    func test_savedSessionProjection_whenProgressIsContradictory_returnsNil() {
        let duplicateSubject = Self.projectionSubject(id: 721, requiresReading: false)
        let duplicateQueue = ExtraStudySessionSnapshot(
            phase: .active,
            modeRawValue: ExtraStudyMode.recentMistakes.rawValue,
            queueSubjectIDs: [721, 721],
            queueSubjects: [duplicateSubject, duplicateSubject],
            currentIndex: 1,
            questionType: .meaning,
            feedback: .none,
            userAnswer: "",
            completedQuestionCount: 1,
            completedSubjectCount: 1
        )
        let mismatchedCompletion = ExtraStudySessionSnapshot(
            phase: .completed,
            modeRawValue: ExtraStudyMode.recentLessons.rawValue,
            queueSubjectIDs: [731, 732],
            queueSubjects: [
                Self.projectionSubject(id: 731, requiresReading: false),
                Self.projectionSubject(id: 732, requiresReading: false)
            ],
            currentIndex: 1,
            questionType: .meaning,
            feedback: .none,
            userAnswer: "",
            completedQuestionCount: 1,
            completedSubjectCount: 1
        )

        #expect(duplicateQueue.savedSessionProjection == nil)
        #expect(mismatchedCompletion.savedSessionProjection == nil)
    }

    @Test("Saved-session projection rejects impossible question progress and terminal answer state")
    func test_savedSessionProjection_whenLifecycleStateIsImpossible_returnsNil() {
        let subjects = [
            Self.projectionSubject(id: 741, requiresReading: false),
            Self.projectionSubject(id: 742, requiresReading: false)
        ]
        let impossibleQuestionCount = ExtraStudySessionSnapshot(
            phase: .active,
            modeRawValue: ExtraStudyMode.recentLessons.rawValue,
            queueSubjectIDs: [741, 742],
            queueSubjects: subjects,
            currentIndex: 1,
            questionType: .meaning,
            feedback: .none,
            userAnswer: "",
            completedQuestionCount: 99,
            completedSubjectCount: 1
        )
        let invalidTerminalState = ExtraStudySessionSnapshot(
            phase: .completed,
            modeRawValue: ExtraStudyMode.burnedItems.rawValue,
            queueSubjectIDs: [741, 742],
            queueSubjects: subjects,
            currentIndex: 2,
            questionType: .reading,
            feedback: .correct,
            userAnswer: "finished",
            completedQuestionCount: 2,
            completedSubjectCount: 2
        )

        #expect(impossibleQuestionCount.savedSessionProjection == nil)
        #expect(invalidTerminalState.savedSessionProjection == nil)
    }

    private static func projectionSubject(
        id: Int,
        requiresReading: Bool
    ) -> ExtraStudySessionSubject {
        ExtraStudySessionSubject(
            subject: SubjectSnapshot(
                id: id,
                object: requiresReading ? "vocabulary" : "radical",
                characters: requiresReading ? "部屋" : "入",
                slug: "projection-\(id)",
                level: 2,
                meanings: [
                    MeaningSnapshot(
                        meaning: "Projection \(id)",
                        primary: true,
                        acceptedAnswer: true
                    )
                ],
                readings: requiresReading
                    ? [ReadingSnapshot(reading: "へや", primary: true, acceptedAnswer: true)]
                    : []
            )
        )
    }
}
