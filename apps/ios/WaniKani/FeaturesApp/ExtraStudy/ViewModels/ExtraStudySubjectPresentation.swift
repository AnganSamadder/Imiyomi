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

        let acceptedMeanings = subject.meanings
            .filter { $0.acceptedAnswer && $0.meaning != resolvedPrimaryMeaning }
            .map(\.meaning)
        let whitelistedMeanings = subject.auxiliaryMeanings
            .filter { $0.type == "whitelist" }
            .map(\.meaning)
        acceptedAlternativeMeanings = Self.uniqueStrings(
            acceptedMeanings + whitelistedMeanings,
            excluding: [Self.meaningComparisonKey(resolvedPrimaryMeaning)]
        )

        let rejectedMeanings = subject.meanings
            .filter { !$0.acceptedAnswer }
            .map(\.meaning)
        let blacklistedMeanings = subject.auxiliaryMeanings
            .filter { $0.type == "blacklist" }
            .map(\.meaning)
        let acceptedMeaningKeys = Set(
            ([resolvedPrimaryMeaning] + acceptedAlternativeMeanings)
                .map(Self.meaningComparisonKey)
        )
        notAcceptedMeanings = Self.uniqueStrings(
            rejectedMeanings + blacklistedMeanings,
            excluding: acceptedMeaningKeys
        )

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
            || !subject.pronunciationAudios.isEmpty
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
            typeLabel: reading.type.map { label(for: $0) }
        )
    }

    private static func label(for rawValue: String) -> String {
        rawValue
            .replacingOccurrences(of: "_", with: " ")
            .split(separator: " ")
            .map { $0.prefix(1).uppercased() + String($0.dropFirst()) }
            .joined(separator: " ")
    }

    private static func uniqueStrings(
        _ values: [String],
        excluding excludedKeys: Set<String> = []
    ) -> [String] {
        var seen = excludedKeys
        return values.filter { value in
            let normalized = meaningComparisonKey(value)
            guard !normalized.isEmpty, seen.insert(normalized).inserted else { return false }
            return true
        }
    }

    /// Mirrors Meaning grading normalization so the read-only answer hierarchy
    /// cannot describe one answer as both accepted and rejected.
    private static func meaningComparisonKey(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: ".", with: "")
    }
}

struct ExtraStudyPronunciationPresentation: Equatable, Identifiable {
    let id: String
    let audio: PronunciationAudio
    let url: URL

    static func playable(from audios: [PronunciationAudio]) -> [Self] {
        let allowedAudios = audios.filter { allowedURL(from: $0.url) != nil }
        return oneEncodingPerLogicalVoice(allowedAudios).compactMap { audio in
            guard let url = allowedURL(from: audio.url) else { return nil }
            return Self(id: logicalVoiceKey(for: audio), audio: audio, url: url)
        }
    }

    private static func allowedURL(from rawValue: String) -> URL? {
        guard let url = URL(string: rawValue) else { return nil }
        if url.isFileURL {
            return url
        }

        guard url.scheme?.lowercased() == "https",
              url.host?.isEmpty == false,
              url.user == nil,
              url.password == nil else {
            return nil
        }
        return url
    }

    private static func oneEncodingPerLogicalVoice(
        _ audios: [PronunciationAudio]
    ) -> [PronunciationAudio] {
        var preferredByVoice: [String: PronunciationAudio] = [:]
        var voiceOrder: [String] = []

        for audio in audios {
            let key = logicalVoiceKey(for: audio)
            if let existing = preferredByVoice[key] {
                if encodingRank(audio.contentType) < encodingRank(existing.contentType) {
                    preferredByVoice[key] = audio
                }
            } else {
                voiceOrder.append(key)
                preferredByVoice[key] = audio
            }
        }

        return voiceOrder.compactMap { preferredByVoice[$0] }
    }

    private static func logicalVoiceKey(for audio: PronunciationAudio) -> String {
        guard let metadata = audio.metadata else { return "url:\(audio.url)" }
        if metadata.voiceActorID > 0 {
            return "actor-id:\(metadata.voiceActorID)"
        }
        let actorName = metadata.voiceActorName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        if !actorName.isEmpty {
            return "actor-name:\(actorName)"
        }
        if metadata.sourceID > 0 {
            return "source-id:\(metadata.sourceID)"
        }
        return "url:\(audio.url)"
    }

    private static func encodingRank(_ contentType: String) -> Int {
        switch contentType.lowercased() {
        case "audio/mpeg", "audio/mp3": 0
        case "audio/wav", "audio/x-wav": 1
        case "audio/ogg": 2
        default: 3
        }
    }
}

private extension String {
    var nonEmptyValue: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
