import Foundation

/// User-visible assignment state used by the subject catalog.
public enum SubjectCatalogState: String, CaseIterable, Sendable, Codable, Hashable {
    case locked
    case inLessons
    case inReviews
    case burned

    public init(assignment: AssignmentSnapshot?) {
        guard let assignment, !assignment.hidden else {
            self = .locked
            return
        }
        if assignment.burnedAt != nil || assignment.srsStage == 9 {
            self = .burned
        } else if assignment.startedAt == nil {
            self = .inLessons
        } else {
            self = .inReviews
        }
    }

    public var displayName: String {
        switch self {
        case .locked: "Locked"
        case .inLessons: "In Lessons"
        case .inReviews: "In Reviews"
        case .burned: "Burned"
        }
    }

    public var systemImage: String {
        switch self {
        case .locked: "lock.fill"
        case .inLessons: "book.fill"
        case .inReviews: "arrow.trianglehead.2.clockwise.rotate.90"
        case .burned: "flame.fill"
        }
    }
}

/// Sendable snapshot of a Subject for use in repositories and ViewModels
public struct SubjectSnapshot: Sendable, Identifiable, Codable, Hashable {
    public let id: Int
    public let object: String
    public let characters: String?
    public let characterImages: [CharacterImage]
    public let slug: String
    public let level: Int
    public let lessonPosition: Int?
    public let documentURL: String?
    public let meanings: [MeaningSnapshot]
    public let readings: [ReadingSnapshot]
    public let meaningMnemonic: String?
    public let meaningHint: String?
    public let readingMnemonic: String?
    public let readingHint: String?
    public let auxiliaryMeanings: [AuxiliaryMeaning]
    public let contextSentences: [ContextSentence]
    public let pronunciationAudios: [PronunciationAudio]
    public let componentSubjectIDs: [Int]
    public let amalgamationSubjectIDs: [Int]
    public let visuallySimilarSubjectIDs: [Int]
    public let partsOfSpeech: [String]
    public var catalogState: SubjectCatalogState?

    public init(
        id: Int,
        object: String,
        characters: String?,
        characterImages: [CharacterImage] = [],
        slug: String,
        level: Int,
        lessonPosition: Int? = nil,
        documentURL: String? = nil,
        meanings: [MeaningSnapshot],
        readings: [ReadingSnapshot],
        meaningMnemonic: String? = nil,
        meaningHint: String? = nil,
        readingMnemonic: String? = nil,
        readingHint: String? = nil,
        auxiliaryMeanings: [AuxiliaryMeaning] = [],
        contextSentences: [ContextSentence] = [],
        pronunciationAudios: [PronunciationAudio] = [],
        componentSubjectIDs: [Int] = [],
        amalgamationSubjectIDs: [Int] = [],
        visuallySimilarSubjectIDs: [Int] = [],
        partsOfSpeech: [String] = [],
        catalogState: SubjectCatalogState? = nil
    ) {
        self.id = id
        self.object = object
        self.characters = characters
        self.characterImages = characterImages
        self.slug = slug
        self.level = level
        self.lessonPosition = lessonPosition
        self.documentURL = documentURL
        self.meanings = meanings
        self.readings = readings
        self.meaningMnemonic = meaningMnemonic
        self.meaningHint = meaningHint
        self.readingMnemonic = readingMnemonic
        self.readingHint = readingHint
        self.auxiliaryMeanings = auxiliaryMeanings
        self.contextSentences = contextSentences
        self.pronunciationAudios = pronunciationAudios
        self.componentSubjectIDs = componentSubjectIDs
        self.amalgamationSubjectIDs = amalgamationSubjectIDs
        self.visuallySimilarSubjectIDs = visuallySimilarSubjectIDs
        self.partsOfSpeech = partsOfSpeech
        self.catalogState = catalogState
    }

    /// Returns accepted meanings (used for answer checking)
    public var acceptedMeanings: [String] {
        meanings.filter { $0.acceptedAnswer }.map { $0.meaning }
    }

    /// Returns accepted readings (used for answer checking)
    public var acceptedReadings: [String] {
        readings.filter { $0.acceptedAnswer }.map { $0.reading }
    }

    /// Returns primary meaning
    public var primaryMeaning: String? {
        meanings.first(where: { $0.primary })?.meaning
    }

    /// Returns primary reading
    public var primaryReading: String? {
        readings.first(where: { $0.primary })?.reading
    }

    /// Prefer legacy PNG artwork when available; current API radicals use SVG.
    public var preferredCharacterImageURL: URL? {
        for contentType in ["image/png", "image/svg+xml"] {
            for image in characterImages where image.contentType.lowercased() == contentType {
                guard let url = URL(string: image.url),
                      url.isFileURL || (url.scheme?.lowercased() == "https" && url.host != nil)
                else { continue }
                return url
            }
        }
        return nil
    }

    /// Whether this subject has readings (kanji/vocabulary)
    public var hasReadings: Bool {
        !readings.isEmpty
    }
}

/// Sendable snapshot of a Meaning
public struct MeaningSnapshot: Sendable, Codable, Hashable {
    public let meaning: String
    public let primary: Bool
    public let acceptedAnswer: Bool

    public init(meaning: String, primary: Bool, acceptedAnswer: Bool) {
        self.meaning = meaning
        self.primary = primary
        self.acceptedAnswer = acceptedAnswer
    }
}

/// Sendable snapshot of a Reading
public struct ReadingSnapshot: Sendable, Codable, Hashable {
    public let reading: String
    public let primary: Bool
    public let acceptedAnswer: Bool
    public let type: String?

    public init(reading: String, primary: Bool, acceptedAnswer: Bool, type: String? = nil) {
        self.reading = reading
        self.primary = primary
        self.acceptedAnswer = acceptedAnswer
        self.type = type
    }
}

/// Sendable snapshot of an Assignment for use in repositories and ViewModels
public struct AssignmentSnapshot: Sendable, Identifiable, Hashable, Codable {
    public let id: Int
    public let subjectID: Int
    public let subjectType: SubjectType
    public let srsStage: Int
    public let availableAt: Date?
    public let unlockedAt: Date?
    public let startedAt: Date?
    public let passedAt: Date?
    public let burnedAt: Date?
    public let hidden: Bool

    public init(
        id: Int,
        subjectID: Int,
        subjectType: SubjectType,
        srsStage: Int,
        availableAt: Date?,
        unlockedAt: Date?,
        startedAt: Date?,
        passedAt: Date?,
        burnedAt: Date?,
        hidden: Bool
    ) {
        self.id = id
        self.subjectID = subjectID
        self.subjectType = subjectType
        self.srsStage = srsStage
        self.availableAt = availableAt
        self.unlockedAt = unlockedAt
        self.startedAt = startedAt
        self.passedAt = passedAt
        self.burnedAt = burnedAt
        self.hidden = hidden
    }

    public var isAvailableForReview: Bool {
        guard let availableAt = availableAt else { return false }
        return availableAt <= Date()
    }

    public var isAvailableForLesson: Bool {
        srsStage == 0 && startedAt == nil && unlockedAt != nil
    }

    public var srsStageName: String {
        switch srsStage {
        case 0: return "Initiate"
        case 1...4: return "Apprentice"
        case 5, 6: return "Guru"
        case 7: return "Master"
        case 8: return "Enlightened"
        case 9: return "Burned"
        default: return "Unknown"
        }
    }
}
