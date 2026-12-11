import XCTest
import Testing
@testable import WaniKaniCore

final class PronunciationAudioSelectorTests: XCTestCase {
    func test_select_masculineOnly_returnsKenichiWhenAvailable() throws {
        let feminine = makeAudio(name: "Kyoko", gender: "female", url: "https://example.com/kyoko.mp3")
        let masculine = makeAudio(name: "Kenichi", gender: "male", url: "https://example.com/kenichi.mp3")

        let selected = PronunciationAudioSelector.select(
            from: [feminine, masculine],
            preference: .masculineOnly,
            randomIndex: 0
        )

        XCTAssertEqual(try XCTUnwrap(selected).url, masculine.url)
    }

    func test_select_masculineOnly_returnsNilWhenMasculineVoiceIsUnavailable() {
        let feminine = makeAudio(name: "Kyoko", gender: "female", url: "https://example.com/kyoko.mp3")

        let selected = PronunciationAudioSelector.select(
            from: [feminine],
            preference: .masculineOnly,
            randomIndex: 0
        )

        XCTAssertNil(selected)
    }

    func test_select_preferMasculine_fallsBackWhenMasculineVoiceIsUnavailable() throws {
        let feminine = makeAudio(name: "Kyoko", gender: "female", url: "https://example.com/kyoko.mp3")

        let selected = PronunciationAudioSelector.select(
            from: [feminine],
            preference: .preferMasculine,
            randomIndex: 0
        )

        XCTAssertEqual(try XCTUnwrap(selected).url, feminine.url)
    }

    func test_select_feminineOnly_returnsFeminineVoiceAndDoesNotFallback() throws {
        let masculine = makeAudio(name: "Kenichi", gender: "male", url: "https://example.com/kenichi.mp3")
        let feminine = makeAudio(name: "Miyuki", gender: "female", url: "https://example.com/miyuki.mp3")

        let selected = PronunciationAudioSelector.select(
            from: [masculine, feminine],
            preference: .feminineOnly,
            randomIndex: 0
        )
        let missing = PronunciationAudioSelector.select(
            from: [masculine],
            preference: .feminineOnly,
            randomIndex: 0
        )

        XCTAssertEqual(try XCTUnwrap(selected).url, feminine.url)
        XCTAssertNil(missing)
    }

    func test_select_preferFeminine_fallsBackToMasculineVoice() throws {
        let masculine = makeAudio(name: "Kenichi", gender: "male", url: "https://example.com/kenichi.mp3")

        let selected = PronunciationAudioSelector.select(
            from: [masculine],
            preference: .preferFeminine,
            randomIndex: 0
        )

        XCTAssertEqual(try XCTUnwrap(selected).url, masculine.url)
    }

    func test_select_preferFeminine_fallsBackToUnclassifiedAvailableVoice() throws {
        let unclassified = PronunciationAudio(
            url: "https://example.com/unclassified.mp3",
            contentType: "audio/mpeg"
        )

        let selected = PronunciationAudioSelector.select(
            from: [unclassified],
            preference: .preferFeminine,
            randomIndex: 0
        )

        XCTAssertEqual(try XCTUnwrap(selected).url, unclassified.url)
    }

    func test_select_random_usesInjectedIndexAcrossAllAvailableVoices() throws {
        let masculine = makeAudio(name: "Kenichi", gender: "male", url: "https://example.com/kenichi.mp3")
        let feminine = makeAudio(name: "Kyoko", gender: "female", url: "https://example.com/kyoko.mp3")

        let selected = PronunciationAudioSelector.select(
            from: [masculine, feminine],
            preference: .random,
            randomIndex: 3
        )

        XCTAssertEqual(try XCTUnwrap(selected).url, feminine.url)
    }

    private func makeAudio(name: String, gender: String, url: String) -> PronunciationAudio {
        PronunciationAudio(
            url: url,
            contentType: "audio/mpeg",
            metadata: AudioMetadata(
                gender: gender,
                sourceID: 1,
                pronunciation: "へや",
                voiceActorID: name == "Kenichi" ? 1 : 2,
                voiceActorName: name,
                voiceDescription: "Fixture voice"
            )
        )
    }
}

struct PronunciationRecordingSelectionTests {
    @Test
    func test_playableRecordings_fourEncodings_returnsTwoSupportedVoices() {
        let audios = [
            audio("kenichi.ogg", type: "audio/ogg", actor: 1),
            audio("kyoko.ogg", type: "audio/ogg", actor: 2),
            audio("kenichi.mp3", type: "audio/mpeg", actor: 1),
            audio("kyoko.mp3", type: "audio/mpeg", actor: 2)
        ]

        let recordings = PronunciationAudioSelector.playableRecordings(from: audios)

        #expect(recordings.map(\.url) == [audios[2].url, audios[3].url])
        #expect(PronunciationAudioSelector.select(
            from: audios, preference: .masculineOnly, randomIndex: 0
        ) == audios[2])
        #expect(PronunciationAudioSelector.select(
            from: audios, preference: .feminineOnly, randomIndex: 0
        ) == audios[3])
    }

    @Test
    func test_playableRecordings_sameActorAndSource_retainsDistinctReadings() {
        let first = audio("gakusha.mp3", type: "audio/mpeg", reading: "がくしゃ")
        let second = audio("gakusya.mp3", type: "audio/mpeg", reading: "がくしや")

        #expect(PronunciationAudioSelector.playableRecordings(from: [first, second]) == [first, second])
    }

    @Test
    func test_playableRecordings_equalEncodingRank_isDeterministic() {
        let later = audio("z.mp3", type: "audio/mpeg")
        let preferred = audio("a.mp3", type: "audio/mpeg")
        let wav = audio("recording.wav", type: "audio/wav")

        #expect(PronunciationAudioSelector.playableRecordings(from: [later, wav, preferred]) == [preferred])
        #expect(PronunciationAudioSelector.playableRecordings(from: [preferred, wav, later]) == [preferred])
    }

    @Test
    func test_playableRecordings_missingIdentity_doesNotMergeUnrelatedRecordings() {
        let missingMetadata = PronunciationAudio(url: "https://example.com/unknown.mp3", contentType: "audio/mpeg")
        let missingActor = audio("anonymous.mp3", type: "audio/mpeg", actor: 0, source: 0, name: "")
        let missingReading = audio("unknown-reading.mp3", type: "audio/mpeg", reading: "")
        let otherMissingReading = audio("other-reading.mp3", type: "audio/mpeg", reading: "")
        let audios = [missingMetadata, missingActor, missingReading, otherMissingReading]

        #expect(PronunciationAudioSelector.playableRecordings(from: audios) == audios)
    }

    @Test
    func test_playableRecordings_missingActorID_usesNameThenSource() {
        let namedOgg = audio("named.ogg", type: "audio/ogg", actor: 0)
        let namedMP3 = audio("named.mp3", type: "audio/mpeg", actor: 0)
        let sourceWav = audio("source.wav", type: "audio/wav", actor: 0, source: 2, name: "")
        let sourceMP3 = audio("source.mp3", type: "audio/mpeg", actor: 0, source: 2, name: "")

        #expect(PronunciationAudioSelector.playableRecordings(
            from: [namedOgg, sourceWav, namedMP3, sourceMP3]
        ) == [namedMP3, sourceMP3])
    }

    @Test
    func test_select_unplayablePreferredVoice_fallsBackOnlyWhenPreferenceAllows() {
        let unsupported = audio("kenichi.ogg", type: "audio/ogg")
        let supported = audio("kyoko.mp3", type: "audio/mpeg", actor: 2)

        #expect(PronunciationAudioSelector.select(
            from: [unsupported, supported], preference: .preferMasculine, randomIndex: 0
        ) == supported)
        #expect(PronunciationAudioSelector.select(
            from: [unsupported, supported], preference: .masculineOnly, randomIndex: 0
        ) == nil)
    }

    @Test(arguments: ["audio/ogg", "application/octet-stream", ""])
    func test_playableRecordings_unsupportedOnly_returnsNoRecording(contentType: String) {
        let unsupported = audio("unsupported", type: contentType)

        #expect(PronunciationAudioSelector.playableRecordings(from: [unsupported]).isEmpty)
        #expect(PronunciationAudioSelector.select(
            from: [unsupported], preference: .random, randomIndex: 0
        ) == nil)
    }

    @Test
    func test_playableRecordings_invalidURLs_doNotHideValidFallback() {
        let metadata = audio("fixture.wav", type: "audio/wav").metadata
        let invalid = PronunciationAudio(
            url: "relative.mp3", contentType: "audio/mpeg", metadata: metadata
        )
        let credentialed = PronunciationAudio(
            url: "https://user:password@example.com/audio.mp3", contentType: "audio/mpeg", metadata: metadata
        )
        let file = PronunciationAudio(
            url: "file:///tmp/fixture.wav", contentType: " Audio/WAV; rate=44100 ", metadata: metadata
        )

        #expect(PronunciationAudioSelector.playableRecordings(from: [invalid, credentialed, file]) == [file])
    }

    private func audio(
        _ path: String,
        type: String,
        actor: Int = 1,
        source: Int = 1,
        name: String? = nil,
        reading: String = "がくしゃ"
    ) -> PronunciationAudio {
        PronunciationAudio(
            url: "https://example.com/\(path)",
            contentType: type,
            metadata: AudioMetadata(
                gender: actor == 2 ? "female" : "male",
                sourceID: source,
                pronunciation: reading,
                voiceActorID: actor,
                voiceActorName: name ?? (actor == 2 ? "Kyoko" : "Kenichi"),
                voiceDescription: "Fixture voice"
            )
        )
    }
}
