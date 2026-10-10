import Foundation
import Testing
import WaniKaniCore

struct HermeticFirstLessonsInitialAccountSeedTests {
    // Local IDs and display-order policy are independently declared expectations.
    // Observed names/slugs do not establish official IDs, answers or lesson order.
    private let expected: [(subjectID: Int, assignmentID: Int, name: String, slug: String)] = [
        (930_001, 940_001, "Barb", "barb"),
        (930_002, 940_002, "Big", "big"),
        (930_003, 940_003, "Construction", "construction"),
        (930_004, 940_004, "Cross", "cross"),
        (930_005, 940_005, "Drop", "drop"),
        (930_006, 940_006, "Enter", "enter"),
        (930_007, 940_007, "Fins", "fins"),
        (930_008, 940_008, "Ground", "ground"),
        (930_009, 940_009, "Gun", "gun"),
        (930_010, 940_010, "Lid", "lid"),
        (930_011, 940_011, "Mountain", "mountain"),
        (930_012, 940_012, "Mouth", "mouth"),
        (930_013, 940_013, "Nine", "nine"),
        (930_014, 940_014, "Person", "person"),
        (930_015, 940_015, "Power", "power"),
        (930_016, 940_016, "Prison", "prison"),
        (930_017, 940_017, "River", "river"),
        (930_018, 940_018, "Seven", "seven"),
        (930_019, 940_019, "Slide", "slide"),
        (930_020, 940_020, "Stick", "stick"),
        (930_021, 940_021, "Sun", "sun"),
        (930_022, 940_022, "Toe", "toe"),
        (930_023, 940_023, "Tree", "tree"),
        (930_024, 940_024, "Two", "two"),
        (930_025, 940_025, "Woman", "woman")
    ]

    @Test(arguments: [1_736_956_800.0, 1_737_043_200.0])
    func test_make_finiteStudyDate_declaresOnlyTheLocalInitialLessonCohort(
        seconds: TimeInterval
    ) throws {
        let studyDate = Date(timeIntervalSince1970: seconds)
        let account = try HermeticFirstLessonsInitialAccountSeed.make(studyDate: studyDate)

        #expect(HermeticFirstLessonsInitialAccountSeed.revision == 1)
        #expect(account.currentLevel == 1)
        #expect(account.reviews.isEmpty)
        #expect(account.lastFullSyncDate == nil)
        try #require(account.subjects.count == 25)
        try #require(account.assignments.count == 25)
        #expect(account.subjects.map(\.id) == expected.map { $0.subjectID })
        #expect(account.assignments.map(\.id) == expected.map { $0.assignmentID })
        #expect(account.assignments.map(\.subjectID) == expected.map { $0.subjectID })
        #expect(Set(account.subjects.map(\.id)).count == 25)
        #expect(Set(account.assignments.map(\.id)).count == 25)
        #expect(Set(account.subjects.map(\.id)).isDisjoint(with: account.assignments.map(\.id)))

        for index in expected.indices {
            let declaration = expected[index]
            let subject = account.subjects[index]
            let assignment = account.assignments[index]
            #expect(subject.id == declaration.subjectID)
            #expect(subject.object == "radical")
            #expect(subject.level == 1)
            #expect(subject.slug == declaration.slug)
            #expect(subject.catalogState == .inLessons)
            #expect(subject.lessonPosition == nil)
            #expect(subject.characters == nil)
            #expect(subject.characterImages.isEmpty)
            #expect(subject.documentURL == nil)
            // The sole accepted display name is a local answer policy, not API data.
            #expect(subject.meanings == [MeaningSnapshot(
                meaning: declaration.name, primary: true, acceptedAnswer: true
            )])
            #expect(subject.primaryMeaning == declaration.name)
            #expect(subject.acceptedMeanings == [declaration.name])
            #expect(subject.readings.isEmpty)
            #expect(subject.auxiliaryMeanings.isEmpty)
            #expect(subject.meaningMnemonic == nil)
            #expect(subject.meaningHint == nil)
            #expect(subject.readingMnemonic == nil)
            #expect(subject.readingHint == nil)
            #expect(subject.componentSubjectIDs.isEmpty)
            #expect(subject.amalgamationSubjectIDs.isEmpty)
            #expect(subject.visuallySimilarSubjectIDs.isEmpty)
            #expect(subject.contextSentences.isEmpty)
            #expect(subject.pronunciationAudios.isEmpty)
            #expect(subject.partsOfSpeech.isEmpty)

            #expect(assignment.id == declaration.assignmentID)
            #expect(assignment.subjectID == declaration.subjectID)
            #expect(assignment.subjectType == .radical)
            #expect(assignment.srsStage == 0)
            #expect(assignment.hidden == false)
            #expect(assignment.unlockedAt == studyDate)
            #expect(assignment.startedAt == nil)
            #expect(assignment.passedAt == nil)
            #expect(assignment.burnedAt == nil)
            #expect(assignment.availableAt == nil)
            #expect(assignment.isAvailableForLesson)
        }

        let repeated = try HermeticFirstLessonsInitialAccountSeed.make(studyDate: studyDate)
        #expect(repeated == account)
    }

    @Test(arguments: [Double.nan, Double.infinity, -Double.infinity])
    func test_make_nonfiniteStudyDate_rejectsWithTheNamedInputError(seconds: TimeInterval) {
        #expect(throws: HermeticFirstLessonsInitialAccountSeedError.invalidStudyDate) {
            _ = try HermeticFirstLessonsInitialAccountSeed.make(
                studyDate: Date(timeIntervalSince1970: seconds)
            )
        }
    }
}
