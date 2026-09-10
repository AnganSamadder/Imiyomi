import XCTest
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
                voiceActorID: 1,
                voiceActorName: name,
                voiceDescription: "Fixture voice"
            )
        )
    }
}
