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
    /// Returns one supported encoding per voice and reading, preserving recording order.
    /// Incomplete identities stay separate rather than hiding potentially different readings.
    public static func playableRecordings(from audios: [PronunciationAudio]) -> [PronunciationAudio] {
        let grouped = Dictionary(grouping: audios, by: recordingIdentity)
        var seen: Set<RecordingIdentity> = []
        return audios.compactMap { audio in
            let identity = recordingIdentity(for: audio)
            guard seen.insert(identity).inserted, let candidates = grouped[identity] else { return nil }
            return preferredSupportedAudio(from: candidates)
        }
    }

    /// Prefers MPEG, then other native formats, with deterministic ties.
    /// Mirrors the lesson audio policy; OGG and unknown formats are not playable options.
    public static func preferredSupportedAudio(from audios: [PronunciationAudio]) -> PronunciationAudio? {
        audios.compactMap { audio -> (audio: PronunciationAudio, rank: Int)? in
            guard let rank = supportedContentTypeRank(audio.contentType),
                  isAllowedURL(audio.url) else { return nil }
            return (audio, rank)
        }
        .sorted { lhs, rhs in
            if lhs.rank != rhs.rank { return lhs.rank < rhs.rank }
            if lhs.audio.contentType != rhs.audio.contentType {
                return lhs.audio.contentType < rhs.audio.contentType
            }
            return lhs.audio.url < rhs.audio.url
        }
        .first?.audio
    }

    public static func select(
        from audios: [PronunciationAudio],
        preference: PronunciationVoicePreference,
        randomIndex: Int? = nil
    ) -> PronunciationAudio? {
        let audios = playableRecordings(from: audios)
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

    private enum RecordingIdentity: Hashable {
        case actorID(Int, reading: String)
        case actorName(String, reading: String)
        case sourceID(Int, reading: String)
        case url(String)
    }

    private static func recordingIdentity(for audio: PronunciationAudio) -> RecordingIdentity {
        guard let metadata = audio.metadata else { return .url(audio.url) }
        let reading = metadata.pronunciation.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !reading.isEmpty else { return .url(audio.url) }
        if metadata.voiceActorID > 0 {
            return .actorID(metadata.voiceActorID, reading: reading)
        }
        let name = metadata.voiceActorName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !name.isEmpty { return .actorName(name, reading: reading) }
        if metadata.sourceID > 0 { return .sourceID(metadata.sourceID, reading: reading) }
        return .url(audio.url)
    }

    private static func isAllowedURL(_ rawValue: String) -> Bool {
        guard let url = URL(string: rawValue) else { return false }
        if url.isFileURL { return true }
        return url.scheme?.lowercased() == "https" && url.host?.isEmpty == false
            && url.user == nil && url.password == nil
    }

    private static func supportedContentTypeRank(_ contentType: String) -> Int? {
        let mimeType = contentType
            .split(separator: ";", maxSplits: 1)
            .first?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        return switch mimeType {
        case "audio/mpeg", "audio/mp3": 0
        case "audio/mp4", "audio/x-m4a": 1
        case "audio/wav", "audio/x-wav", "audio/vnd.wave": 2
        case "audio/aiff", "audio/x-aiff": 3
        case "audio/x-caf": 4
        default: nil
        }
    }

    private static func isMasculine(_ audio: PronunciationAudio) -> Bool {
        audio.metadata?.voiceActorName.localizedCaseInsensitiveCompare("Kenichi") == .orderedSame ||
            audio.metadata?.gender.localizedCaseInsensitiveCompare("male") == .orderedSame
    }

    private static func isFeminine(_ audio: PronunciationAudio) -> Bool {
        audio.metadata?.gender.localizedCaseInsensitiveCompare("female") == .orderedSame
    }
}
