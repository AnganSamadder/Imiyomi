import SwiftUI
import XCTest
@testable import WaniKani

@MainActor
final class JapaneseTypographyTests: XCTestCase {
    func test_studyGlyphsUseJapaneseFormsInChineseTypesettingContext() throws {
        // These Han characters have visibly different Japanese and Chinese forms.
        for sample in ["新", "直", "骨", "令", "道", "海", "者", "都", "真", "角", "冷", "誤", "新しい"] {
            for size in [DynamicTypeSize.large, .accessibility3] {
                for scheme in [ColorScheme.light, .dark] {
                    let text = Text(verbatim: sample).font(.title.bold())
                    let actual = try render(Text(japanese: sample).font(.title.bold()), size: size, scheme: scheme)
                    let japanese = try render(text.typesettingLanguage(
                        .explicit(Locale.Language(languageCode: .japanese))
                    ), size: size, scheme: scheme)
                    let chinese = try render(text, size: size, scheme: scheme)
                    if sample == "新", size == .large, scheme == .light {
                        for (name, image) in [("Chinese fallback", chinese), ("Japanese glyph", actual)] {
                            let attachment = XCTAttachment(image: image)
                            attachment.name = name
                            attachment.lifetime = .keepAlways
                            add(attachment)
                        }
                    }
                    XCTAssertEqual(actual.pngData(), japanese.pngData(), "Japanese forms: \(sample)")
                    XCTAssertNotEqual(
                        japanese.pngData(), chinese.pngData(),
                        "Control must expose regional fallback: \(sample)"
                    )
                }
            }
        }
    }

    func test_englishFontAndDynamicTypeArePreserved() throws {
        let text = Text(verbatim: "Reviews 1,234").font(.title.bold())
        let actual = try render(Text(japanese: "Reviews 1,234").font(.title.bold()))
        XCTAssertEqual(actual.pngData(), try render(text).pngData())
        let large = try render(Text(japanese: "Reviews 1,234").font(.title.bold()), size: .accessibility3)
        XCTAssertGreaterThan(large.size.width, actual.size.width)
        XCTAssertGreaterThan(large.size.height, actual.size.height)
    }

    func test_wrappedEnglishRetainsLineBreaksAndDimensions() throws {
        let samples = [
            "Your completed answers and original timestamp are stored on this device. "
                + "This review will not be sent again while its server status is uncertain.",
            "Search by characters, meaning, reading, slug or word type. "
                + "The first submitted search downloads the subject catalog."
        ]
        for sample in samples {
            for (style, font) in [("body", Font.body), ("footnote", .footnote)] {
                for width in [CGFloat(280), 340] {
                    for size in [DynamicTypeSize.large, .accessibility3] {
                        let text = Text(verbatim: sample).font(font)
                            .frame(width: width, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                        let original = try render(text, size: size, language: .automatic)
                        let updatedText = Text(japanese: sample).font(font)
                            .frame(width: width, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                        let updated = try render(updatedText, size: size, language: .automatic)
                        XCTAssertEqual(updated.size, original.size)
                        let context = "\(style), width \(width), size \(size), \(sample.prefix(20))"
                        if updated.pngData() != original.pngData() {
                            for (name, image) in [("Original", original), ("Japanese glyphs", updated)] {
                                let attachment = XCTAttachment(image: image)
                                attachment.name = "\(context) - \(name)"
                                attachment.lifetime = .keepAlways
                                add(attachment)
                            }
                        }
                        XCTAssertEqual(updated.pngData(), original.pngData(), context)
                    }
                }
            }
        }
    }

    func test_mixedTextKeepsOtherLanguagesAndMarkupStyling() throws {
        var source = AttributedString("English 新かな 𠮷 辻\u{E0100} 😀")
        source.languageIdentifier = "en"
        let japanese = try XCTUnwrap(source.range(of: "新かな"))
        source[japanese].foregroundColor = .pink
        source[japanese].backgroundColor = .yellow
        source[japanese].font = .headline

        let updated = JapaneseTypography.applying(to: source)
        XCTAssertEqual(String(updated.characters), String(source.characters))
        XCTAssertEqual(updated[japanese].languageIdentifier, "ja")
        XCTAssertEqual(updated[japanese].foregroundColor, .pink)
        XCTAssertEqual(updated[japanese].backgroundColor, .yellow)
        XCTAssertEqual(updated[japanese].font, .headline)
        for token in ["𠮷", "辻\u{E0100}"] {
            XCTAssertEqual(updated[try XCTUnwrap(updated.range(of: token))].languageIdentifier, "ja")
        }
        for token in ["English", "😀"] {
            XCTAssertEqual(updated[try XCTUnwrap(updated.range(of: token))].languageIdentifier, "en")
        }
    }

    private func render<Content: View>(
        _ content: Content, size: DynamicTypeSize = .large, scheme: ColorScheme = .light,
        language: TypesettingLanguage = .explicit(Locale.Language(identifier: "zh-Hans"))
    ) throws -> UIImage {
        let renderer = ImageRenderer(content: content
            .fixedSize()
            .padding(8)
            .foregroundStyle(scheme == .light ? Color.black : .white)
            .background(scheme == .light ? Color.white : .black)
            .typesettingLanguage(language)
            .environment(\.locale, Locale(identifier: "en_US"))
            .environment(\.dynamicTypeSize, size)
            .environment(\.colorScheme, scheme))
        renderer.scale = 2
        return try XCTUnwrap(renderer.uiImage)
    }
}
