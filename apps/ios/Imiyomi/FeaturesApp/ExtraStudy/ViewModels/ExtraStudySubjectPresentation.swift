import Foundation
import WaniKaniCore

/// Read-only study content derived from the exact subject already held by an
/// Extra Study session. This boundary never fetches, mutates, or broadens the
/// server's accepted-answer policy.
struct ExtraStudySubjectPresentation: Equatable {
    struct ReadingAnswer: Equatable, Hashable {
        let text: String
        let typeLabel: String?
    }

    let displayName: String
    let subjectTypeLabel: String
    let levelText: String
    let primaryMeaning: String
    let acceptedAlternativeMeanings: [String]
    let notAcceptedMeanings: [String]
    let primaryReading: ReadingAnswer?
    let acceptedAlternativeReadings: [ReadingAnswer]
    let notAcceptedReadings: [ReadingAnswer]
    let hasStudyContent: Bool

    init(subject: SubjectSnapshot) {
        displayName = subject.characters?.trimmingCharacters(in: .whitespacesAndNewlines)
            .nonEmptyValue ?? subject.slug
        subjectTypeLabel = Self.label(for: subject.object)
        levelText = "Level \(subject.level)"

        let primaryMeaningSnapshot = subject.meanings.first {
            $0.primary && $0.acceptedAnswer
        } ?? subject.meanings.first(where: \.acceptedAnswer)
        let resolvedPrimaryMeaning = primaryMeaningSnapshot?.meaning ?? subject.slug
        primaryMeaning = resolvedPrimaryMeaning

        let alternatives = AnswerChecker.extraStudyAlternativeMeanings(
            for: subject, excluding: resolvedPrimaryMeaning
        )
        acceptedAlternativeMeanings = alternatives.accepted
        notAcceptedMeanings = alternatives.rejected

        let acceptedReadings = subject.readings.filter(\.acceptedAnswer)
        let primaryReadingSnapshot = acceptedReadings.first(where: \.primary)
            ?? acceptedReadings.first
        primaryReading = primaryReadingSnapshot.map(Self.readingAnswer)
        acceptedAlternativeReadings = acceptedReadings
            .filter { reading in
                guard let primaryReadingSnapshot else { return true }
                return reading != primaryReadingSnapshot
            }
            .map(Self.readingAnswer)
        notAcceptedReadings = subject.readings
            .filter { !$0.acceptedAnswer }
            .map(Self.readingAnswer)

        hasStudyContent = subject.meaningMnemonic?.nonEmptyValue != nil
            || subject.meaningHint?.nonEmptyValue != nil
            || subject.readingMnemonic?.nonEmptyValue != nil
            || subject.readingHint?.nonEmptyValue != nil
            || !subject.contextSentences.isEmpty
            || !subject.partsOfSpeech.isEmpty
            || !PronunciationAudioSelector.playableRecordings(from: subject.pronunciationAudios).isEmpty
            || !acceptedAlternativeMeanings.isEmpty
            || !notAcceptedMeanings.isEmpty
            || !acceptedAlternativeReadings.isEmpty
            || !notAcceptedReadings.isEmpty
    }

    var identityAccessibilityLabel: String {
        "\(displayName), \(primaryMeaning), \(subjectTypeLabel), \(levelText)"
    }

    private static func readingAnswer(_ reading: ReadingSnapshot) -> ReadingAnswer {
        ReadingAnswer(
            text: reading.reading,
            typeLabel: StudyContentLabels.readingType(reading.type)
        )
    }

    private static func label(for rawValue: String) -> String {
        rawValue
            .replacingOccurrences(of: "_", with: " ")
            .split(separator: " ")
            .map { $0.prefix(1).uppercased() + String($0.dropFirst()) }
            .joined(separator: " ")
    }
}

struct ExtraStudyPronunciationPresentation: Equatable, Identifiable {
    let id: String
    let audio: PronunciationAudio
    let url: URL

    static func playable(from audios: [PronunciationAudio]) -> [Self] {
        PronunciationAudioSelector.playableRecordings(from: audios).compactMap { audio in
            guard let url = URL(string: audio.url) else { return nil }
            return Self(id: audio.url, audio: audio, url: url)
        }
    }
}

private extension String {
    var nonEmptyValue: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
