import Foundation

public struct ExtraStudySessionSubject: Codable, Equatable, Sendable {
    public struct Meaning: Codable, Equatable, Sendable {
        public let text: String
        public let isPrimary: Bool
        public let isAcceptedAnswer: Bool
    }

    public struct Reading: Codable, Equatable, Sendable {
        public let text: String
        public let isPrimary: Bool
        public let isAcceptedAnswer: Bool
        public let type: String?
    }

    public let id: Int
    public let object: String
    public let characters: String?
    public let characterImages: [CharacterImage]?
    public let slug: String
    public let level: Int
    public let meanings: [Meaning]
    public let readings: [Reading]
    public let meaningMnemonic: String?
    public let meaningHint: String?
    public let readingMnemonic: String?
    public let readingHint: String?
    public let pronunciationAudios: [PronunciationAudio]
    public let auxiliaryMeanings: [AuxiliaryMeaning]?
    public let contextSentences: [ContextSentence]?
    public let partsOfSpeech: [String]?

    public init(subject: SubjectSnapshot) {
        id = subject.id
        object = subject.object
        characters = subject.characters
        characterImages = subject.characterImages
        slug = subject.slug
        level = subject.level
        meanings = subject.meanings.map {
            Meaning(text: $0.meaning, isPrimary: $0.primary, isAcceptedAnswer: $0.acceptedAnswer)
        }
        readings = subject.readings.map {
            Reading(
                text: $0.reading,
                isPrimary: $0.primary,
                isAcceptedAnswer: $0.acceptedAnswer,
                type: $0.type
            )
        }
        meaningMnemonic = subject.meaningMnemonic
        meaningHint = subject.meaningHint
        readingMnemonic = subject.readingMnemonic
        readingHint = subject.readingHint
        pronunciationAudios = subject.pronunciationAudios
        auxiliaryMeanings = subject.auxiliaryMeanings
        contextSentences = subject.contextSentences
        partsOfSpeech = subject.partsOfSpeech
    }

    public var subject: SubjectSnapshot {
        SubjectSnapshot(
            id: id,
            object: object,
            characters: characters,
            characterImages: characterImages ?? [],
            slug: slug,
            level: level,
            meanings: meanings.map {
                MeaningSnapshot(
                    meaning: $0.text,
                    primary: $0.isPrimary,
                    acceptedAnswer: $0.isAcceptedAnswer
                )
            },
            readings: readings.map {
                ReadingSnapshot(
                    reading: $0.text,
                    primary: $0.isPrimary,
                    acceptedAnswer: $0.isAcceptedAnswer,
                    type: $0.type
                )
            },
            meaningMnemonic: meaningMnemonic,
            meaningHint: meaningHint,
            readingMnemonic: readingMnemonic,
            readingHint: readingHint,
            auxiliaryMeanings: auxiliaryMeanings ?? [],
            contextSentences: contextSentences ?? [],
            pronunciationAudios: pronunciationAudios,
            partsOfSpeech: partsOfSpeech ?? []
        )
    }
}

public enum ExtraStudyRetryGuidance: String, Codable, Equatable, Sendable {
    case useKanaOnly
    case useSmallKana
    case useAcceptedKanjiReading
    case includeVerbPrefix
    case useReadingNotMeaning
    case useMeaningNotReading
}

public struct ExtraStudySessionSnapshot: Codable, Equatable, Sendable {
    public enum Phase: String, Codable, Sendable {
        case active
        case completed
        case rollover
    }

    public enum QuestionType: String, Codable, Sendable {
        case meaning
        case reading
    }

    public enum Feedback: Codable, Equatable, Sendable {
        case none
        case correct
        case incorrect(expected: String)
        case guidance(ExtraStudyRetryGuidance)
    }

    public let phase: Phase
    public let modeRawValue: String
    public let queueSubjectIDs: [Int]
    public let queueSubjects: [ExtraStudySessionSubject]?
    public let currentIndex: Int
    public let questionType: QuestionType
    public let feedback: Feedback
    public let userAnswer: String
    public let completedQuestionCount: Int
    public let completedSubjectCount: Int
    public let pronunciationSelectionSeed: Int?
    public let pendingRolloverSubjectIDsByModeRawValue: [String: [Int]]?

    public init(
        phase: Phase,
        modeRawValue: String,
        queueSubjectIDs: [Int],
        queueSubjects: [ExtraStudySessionSubject]? = nil,
        currentIndex: Int,
        questionType: QuestionType,
        feedback: Feedback,
        userAnswer: String,
        completedQuestionCount: Int,
        completedSubjectCount: Int,
        pronunciationSelectionSeed: Int? = nil,
        pendingRolloverSubjectIDsByModeRawValue: [String: [Int]]? = nil
    ) {
        self.phase = phase
        self.modeRawValue = modeRawValue
        self.queueSubjectIDs = queueSubjectIDs
        self.queueSubjects = queueSubjects
        self.currentIndex = currentIndex
        self.questionType = questionType
        self.feedback = feedback
        self.userAnswer = userAnswer
        self.completedQuestionCount = completedQuestionCount
        self.completedSubjectCount = completedSubjectCount
        self.pronunciationSelectionSeed = pronunciationSelectionSeed
        self.pendingRolloverSubjectIDsByModeRawValue = pendingRolloverSubjectIDsByModeRawValue
    }

    public var mode: ExtraStudyMode? {
        ExtraStudyMode(rawValue: modeRawValue)
    }

    private struct Envelope: Codable {
        let version: Int
        let snapshot: ExtraStudySessionSnapshot
    }

    private static let currentVersion = 1

    public func encodedForStorage(using encoder: JSONEncoder) throws -> Data {
        try encoder.encode(Envelope(version: Self.currentVersion, snapshot: self))
    }

    public static func decodeStoredSession(_ data: Data, using decoder: JSONDecoder = JSONDecoder()) -> Self? {
        guard let envelope = try? decoder.decode(Envelope.self, from: data),
              envelope.version == currentVersion else { return nil }
        return envelope.snapshot
    }

    public enum RestorationValidation: Sendable {
        case restored(
            mode: ExtraStudyMode,
            queue: [SubjectSnapshot],
            pendingRolloverSubjectIDsByMode: [ExtraStudyMode: [Int]]
        )
        case unresolvedLegacyQueue(mode: ExtraStudyMode, itemCount: Int)
        case invalid
    }

    /// Without a catalog only embedded queues can prove that a session is complete.
    public func validatedRestoration(legacyCatalog: ExtraStudySnapshot?) -> RestorationValidation {
        guard let mode,
              !queueSubjectIDs.isEmpty,
              Set(queueSubjectIDs).count == queueSubjectIDs.count else {
            return .invalid
        }

        let restoredQueue: [SubjectSnapshot]
        if let persistedSubjects = queueSubjects {
            guard persistedSubjects.map(\.id) == queueSubjectIDs,
                  persistedSubjects.allSatisfy({ isValidPersistedSubject($0) }) else {
                return .invalid
            }
            restoredQueue = persistedSubjects.map(\.subject)
        } else {
            guard let legacyCatalog else {
                return .unresolvedLegacyQueue(
                    mode: mode,
                    itemCount: queueSubjectIDs.count
                )
            }
            let subjectsByID = Dictionary(
                legacyCatalog.subjects(for: mode).map { ($0.id, $0) },
                uniquingKeysWith: { first, _ in first }
            )
            restoredQueue = queueSubjectIDs.compactMap { subjectsByID[$0] }
            guard restoredQueue.count == queueSubjectIDs.count else {
                return .unresolvedLegacyQueue(
                    mode: mode,
                    itemCount: queueSubjectIDs.count
                )
            }
        }

        guard restoredQueue.count == queueSubjectIDs.count,
              currentIndex >= 0,
              currentIndex <= restoredQueue.count,
              completedQuestionCount >= 0,
              completedSubjectCount >= 0 else {
            return .invalid
        }

        let completedQueueQuestionCount = restoredQueue
            .prefix(currentIndex)
            .reduce(into: 0) { count, subject in
                count += Self.requiresReadingQuestion(for: subject) ? 2 : 1
            }

        guard let pendingRolloverSubjectIDsByMode = validatedPendingRolloverSubjectIDs(
            pendingRolloverSubjectIDsByModeRawValue
        ) else {
            return .invalid
        }

        switch phase {
        case .active:
            guard restoredQueue.indices.contains(currentIndex),
                  completedSubjectCount == currentIndex,
                  pendingRolloverSubjectIDsByMode[mode] == nil,
                  hasValidAnswerState else {
                return .invalid
            }

            let currentSubject = restoredQueue[currentIndex]
            var expectedQuestionCount = completedQueueQuestionCount
            switch questionType {
            case .meaning:
                if feedback == .correct {
                    expectedQuestionCount += 1
                }
            case .reading:
                guard Self.requiresReadingQuestion(for: currentSubject) else { return .invalid }
                expectedQuestionCount += 1
                if feedback == .correct {
                    expectedQuestionCount += 1
                }
            }
            guard completedQuestionCount == expectedQuestionCount else { return .invalid }

        case .completed:
            let expectedQuestionCount = restoredQueue.reduce(into: 0) { count, subject in
                count += Self.requiresReadingQuestion(for: subject) ? 2 : 1
            }
            guard currentIndex == restoredQueue.count,
                  completedSubjectCount == restoredQueue.count,
                  completedQuestionCount == expectedQuestionCount,
                  pendingRolloverSubjectIDsByMode[mode] == nil,
                  questionType == .meaning,
                  feedback == .none,
                  userAnswer.isEmpty else {
                return .invalid
            }
        case .rollover:
            let expectedQuestionCount = restoredQueue.reduce(into: 0) { count, subject in
                count += Self.requiresReadingQuestion(for: subject) ? 2 : 1
            }
            guard currentIndex == restoredQueue.count,
                  completedSubjectCount == restoredQueue.count,
                  completedQuestionCount == expectedQuestionCount,
                  questionType == .meaning,
                  feedback == .none,
                  userAnswer.isEmpty else {
                return .invalid
            }
            if pendingRolloverSubjectIDsByModeRawValue != nil,
               pendingRolloverSubjectIDsByMode[mode] != queueSubjectIDs {
                return .invalid
            }
        }

        return .restored(
            mode: mode,
            queue: restoredQueue,
            pendingRolloverSubjectIDsByMode: pendingRolloverSubjectIDsByMode
        )
    }

    private func validatedPendingRolloverSubjectIDs(
        _ rawValue: [String: [Int]]?
    ) -> [ExtraStudyMode: [Int]]? {
        guard let rawValue else { return [:] }
        guard rawValue.count <= ExtraStudyMode.allCases.count else { return nil }

        var validated: [ExtraStudyMode: [Int]] = [:]
        for (modeRawValue, subjectIDs) in rawValue {
            guard let mode = ExtraStudyMode(rawValue: modeRawValue),
                  !subjectIDs.isEmpty,
                  subjectIDs.allSatisfy({ $0 > 0 }),
                  Set(subjectIDs).count == subjectIDs.count else {
                return nil
            }
            validated[mode] = subjectIDs
        }
        return validated
    }

    private func isValidPersistedSubject(_ subject: ExtraStudySessionSubject) -> Bool {
        subject.id > 0
            && !subject.object.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !subject.slug.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && subject.level > 0
            && subject.meanings.contains {
                $0.isAcceptedAnswer && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
    }

    private var hasValidAnswerState: Bool {
        let trimmedAnswer = userAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
        switch feedback {
        case .none:
            return true
        case .correct:
            return !trimmedAnswer.isEmpty
        case let .incorrect(expected):
            return !trimmedAnswer.isEmpty
                && !expected.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .guidance:
            return !trimmedAnswer.isEmpty
        }
    }

    private static func requiresReadingQuestion(for subject: SubjectSnapshot) -> Bool {
        !subject.acceptedReadings.isEmpty
    }
}
