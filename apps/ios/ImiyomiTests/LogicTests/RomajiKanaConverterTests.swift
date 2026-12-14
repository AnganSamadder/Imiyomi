import XCTest
@testable import WaniKaniCore

final class RomajiKanaConverterTests: XCTestCase {
    func test_convert_hiragana_murabito() {
        XCTAssertEqual(RomajiKanaConverter.convert("murabito", targetScript: .hiragana), "むらびと")
    }

    func test_convert_sokuon_doubleConsonant_keepsTrailingCluster() {
        XCTAssertEqual(RomajiKanaConverter.convert("tt", targetScript: .hiragana), "っt")
    }

    func test_convert_nn_toN() {
        XCTAssertEqual(RomajiKanaConverter.convert("nn", targetScript: .hiragana), "ん")
    }

    func test_convert_onyomi_toKatakana() {
        XCTAssertEqual(RomajiKanaConverter.convert("gen", targetScript: .katakana), "ゲン")
    }

    func test_convert_incrementalN_preservesOfficialDisambiguationAndFinalization() {
        for (input, expected) in [("n", "n"), ("nya", "にゃ"), ("ona", "おな"),
                                  ("onna", "おんあ"), ("onnna", "おんな"), ("gen", "げn")] {
            let draft = input.reduce(into: "") { text, character in
                text = RomajiKanaConverter.convert(
                    text + String(character), targetScript: .hiragana, finalizeTrailingN: false
                )
            }
            XCTAssertEqual(draft, expected, input)
        }
        XCTAssertEqual(
            RomajiKanaConverter.convert("ny", targetScript: .katakana, finalizeTrailingN: false), "ny"
        )
        XCTAssertEqual(
            RomajiKanaConverter.convert("nya", targetScript: .katakana, finalizeTrailingN: false), "ニャ"
        )
        XCTAssertEqual(RomajiKanaConverter.convert("げn", targetScript: .hiragana), "げん")
    }
}
