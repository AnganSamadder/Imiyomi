import Foundation

/// A native vocabulary-pronunciation selection policy.
public enum PronunciationVoicePreference: String, Codable, Sendable, CaseIterable, Identifiable {
    case masculineOnly
    case preferMasculine
    case feminineOnly
    case preferFeminine
    case random

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .masculineOnly: "Masculine Only"
        case .preferMasculine: "Prefer Masculine"
        case .feminineOnly: "Feminine Only"
        case .preferFeminine: "Prefer Feminine"
        case .random: "Random"
        }
    }
}

/// Selects an available pronunciation without changing remote WaniKani settings.
public enum PronunciationAudioSelector {
    public static func select(
        from audios: [PronunciationAudio],
        preference: PronunciationVoicePreference,
        randomIndex: Int? = nil
    ) -> PronunciationAudio? {
        let masculine = audios.filter(isMasculine)
        let feminine = audios.filter(isFeminine)
        let candidates: [PronunciationAudio]

        switch preference {
        case .masculineOnly:
            candidates = masculine
        case .preferMasculine:
            candidates = masculine.isEmpty ? audios : masculine
        case .feminineOnly:
            candidates = feminine
        case .preferFeminine:
            candidates = feminine.isEmpty ? audios : feminine
        case .random:
            candidates = audios
        }

        guard !candidates.isEmpty else { return nil }
        guard let randomIndex else { return candidates.randomElement() }
        let normalizedIndex = ((randomIndex % candidates.count) + candidates.count) % candidates.count
        return candidates[normalizedIndex]
    }

    private static func isMasculine(_ audio: PronunciationAudio) -> Bool {
        audio.metadata?.voiceActorName.localizedCaseInsensitiveCompare("Kenichi") == .orderedSame ||
            audio.metadata?.gender.localizedCaseInsensitiveCompare("male") == .orderedSame
    }

    private static func isFeminine(_ audio: PronunciationAudio) -> Bool {
        audio.metadata?.gender.localizedCaseInsensitiveCompare("female") == .orderedSame
    }
}
