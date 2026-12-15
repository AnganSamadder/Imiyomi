import Foundation

/// Local construction failures for the fixture-only first-lessons declaration.
public enum HermeticFirstLessonsInitialAccountSeedError: Error, Equatable, LocalizedError, Sendable {
    /// Retained diagnostic from the unavailable TESTPREP construction contract.
    case initialSeedUnavailable
    /// A nonfinite study date cannot anchor the deterministic initial account.
    case invalidStudyDate

    /// Non-sensitive diagnostics for unavailable construction or invalid local input.
    public var errorDescription: String? {
        switch self {
        case .initialSeedUnavailable:
            "The fixture-local first-lessons initial seed is not implemented."
        case .invalidStudyDate:
            "The fixture-local first-lessons study date must be finite."
        }
    }
}

/// A pure, initial-only fixture declaration, not an official subject/API roster.
///
/// This API owns no storage, transport, account restoration or production dependencies.
/// Root must establish fresh versioned admission before using the returned seed.
public enum HermeticFirstLessonsInitialAccountSeed {
    /// Revision of the declared local behavior contract, not an official API revision.
    public static let revision = 1

    /// Constructs only a fresh fixture account anchored to the caller's study date.
    ///
    /// Local identities and array order declare a deterministic fixture display policy,
    /// not official API identities or initial lesson order. Each display name is the
    /// sole accepted primary meaning under a synthetic answer policy, not API flags.
    /// Unknown study content stays nil or empty. No restored account can be supplied.
    /// Throws `invalidStudyDate` for a nonfinite date before constructing account data.
    public static func make(studyDate: Date) throws -> HermeticFixtureAccountProjection {
        guard studyDate.timeIntervalSince1970.isFinite else {
            throw HermeticFirstLessonsInitialAccountSeedError.invalidStudyDate
        }

        // Local-only IDs are disjoint within this graph, not globally reserved ranges.
        let declarations: [(subjectID: Int, assignmentID: Int, name: String, slug: String)] = [
            (930001, 940001, "Barb", "barb"),
            (930002, 940002, "Big", "big"),
            (930003, 940003, "Construction", "construction"),
            (930004, 940004, "Cross", "cross"),
            (930005, 940005, "Drop", "drop"),
            (930006, 940006, "Enter", "enter"),
            (930007, 940007, "Fins", "fins"),
            (930008, 940008, "Ground", "ground"),
            (930009, 940009, "Gun", "gun"),
            (930010, 940010, "Lid", "lid"),
            (930011, 940011, "Mountain", "mountain"),
            (930012, 940012, "Mouth", "mouth"),
            (930013, 940013, "Nine", "nine"),
            (930014, 940014, "Person", "person"),
            (930015, 940015, "Power", "power"),
            (930016, 940016, "Prison", "prison"),
            (930017, 940017, "River", "river"),
            (930018, 940018, "Seven", "seven"),
            (930019, 940019, "Slide", "slide"),
            (930020, 940020, "Stick", "stick"),
            (930021, 940021, "Sun", "sun"),
            (930022, 940022, "Toe", "toe"),
            (930023, 940023, "Tree", "tree"),
            (930024, 940024, "Two", "two"),
            (930025, 940025, "Woman", "woman")
        ]
        let subjects = declarations.map { declaration in
            SubjectSnapshot(
                id: declaration.subjectID,
                object: SubjectType.radical.rawValue,
                characters: nil,
                slug: declaration.slug,
                level: 1,
                lessonPosition: nil,
                documentURL: nil,
                meanings: [MeaningSnapshot(
                    meaning: declaration.name, primary: true, acceptedAnswer: true
                )],
                readings: []
            )
        }
        let assignments = declarations.map { declaration in
            AssignmentSnapshot(
                id: declaration.assignmentID,
                subjectID: declaration.subjectID,
                subjectType: .radical,
                srsStage: 0,
                availableAt: nil,
                unlockedAt: studyDate,
                startedAt: nil,
                passedAt: nil,
                burnedAt: nil,
                hidden: false
            )
        }
        return try HermeticFixtureAccountProjection(
            currentLevel: 1,
            subjects: subjects,
            assignments: assignments,
            reviews: [],
            lastFullSyncDate: nil
        )
    }
}
